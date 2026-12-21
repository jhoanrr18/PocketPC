import asyncio
import ctypes
import json
import logging
import os
import secrets
import shutil
import socket
import subprocess
import sys
import threading
import uuid
from pathlib import Path

import psutil
import qrcode
from fastapi import (
    Depends,
    FastAPI,
    Header,
    HTTPException,
    WebSocket,
    WebSocketDisconnect,
)
from pydantic import BaseModel, Field

app = FastAPI(title="Pocket PC - Control del computador")
logger = logging.getLogger(__name__)

CONFIG_PATH = Path(__file__).with_name("config.json")
APPS_PATH = Path(__file__).with_name("apps.json")
APPS_LOCK = threading.RLock()


def _load_settings():
    try:
        settings = json.loads(CONFIG_PATH.read_text(encoding="utf-8"))
    except FileNotFoundError:
        settings = {}
    except json.JSONDecodeError as error:
        raise RuntimeError(f"Invalid JSON in {CONFIG_PATH}") from error

    if not isinstance(settings, dict):
        raise RuntimeError(f"{CONFIG_PATH} must contain a JSON object")

    changed = False
    token = settings.get("token")
    if token is None:
        settings["token"] = secrets.token_urlsafe(32)
        changed = True
    elif not isinstance(token, str) or len(token) < 32:
        raise RuntimeError("The token in config.json must be at least 32 characters")

    if "host" not in settings or "port" not in settings:
        changed = True
    host = settings.get("host", "0.0.0.0")
    if not isinstance(host, str) or not host.strip():
        raise RuntimeError("The host in config.json must be a non-empty string")
    settings["host"] = host

    port = settings.get("port", 8000)
    if type(port) is not int or not 1 <= port <= 65535:
        raise RuntimeError("The port in config.json must be between 1 and 65535")
    settings["port"] = port
    if changed:
        CONFIG_PATH.write_text(
            json.dumps(settings, indent=2) + "\n",
            encoding="utf-8",
        )
    return settings


SETTINGS = _load_settings()


def require_token(x_token: str | None = Header(default=None, alias="X-Token")):
    if not x_token or not secrets.compare_digest(x_token, SETTINGS["token"]):
        raise HTTPException(status_code=401, detail="Token inválido o ausente")


@app.on_event("startup")
async def log_token_location():
    logger.info("Token de acceso almacenado localmente en %s", CONFIG_PATH)
    print_pairing_qr()


def _local_ipv4_addresses():
    addresses = {
        address.address
        for interface_addresses in psutil.net_if_addrs().values()
        for address in interface_addresses
        if address.family == socket.AF_INET
        and not address.address.startswith(("127.", "169.254."))
    }
    return sorted(addresses)


def _pairing_payload(ip):
    return json.dumps(
        {"ip": ip, "port": SETTINGS["port"], "token": SETTINGS["token"]},
        separators=(",", ":"),
    )


def _pairing_qr(ip):
    qr = qrcode.QRCode(border=2)
    qr.add_data(_pairing_payload(ip))
    qr.make(fit=True)
    return qr


def print_pairing_qr():
    addresses = _local_ipv4_addresses()
    if not addresses:
        logger.warning("No se encontraron direcciones IPv4 para emparejar.")
        return
    if not sys.stdout.isatty():
        logger.info("QR de emparejamiento omitido: la salida no es una terminal interactiva.")
        return

    for ip in addresses:
        print(f"\nEscanea este QR desde Pocket PC ({ip}:{SETTINGS['port']}):")
        _pairing_qr(ip).print_ascii(invert=True)


# Modelos para recibir acciones
class OpenRequest(BaseModel):
    app: str


class MediaRequest(BaseModel):
    action: str


class AppCreateRequest(BaseModel):
    name: str = Field(min_length=1, max_length=64)
    path: str = Field(min_length=1, max_length=260)


class PowerRequest(BaseModel):
    action: str


DEFAULT_APPS = [
    {"id": "calc", "name": "Calculadora", "path": "calc.exe", "type": "app"},
    {"id": "notepad", "name": "Bloc de notas", "path": "notepad.exe", "type": "app"},
]


def _read_apps():
    with APPS_LOCK:
        try:
            apps = json.loads(APPS_PATH.read_text(encoding="utf-8"))
        except FileNotFoundError:
            APPS_PATH.write_text(
                json.dumps(DEFAULT_APPS, indent=2) + "\n",
                encoding="utf-8",
            )
            return list(DEFAULT_APPS)
        except json.JSONDecodeError as error:
            raise RuntimeError(f"Invalid JSON in {APPS_PATH}") from error

    if not isinstance(apps, list):
        raise RuntimeError(f"{APPS_PATH} must contain a JSON array")
    for app_item in apps:
        if (
            not isinstance(app_item, dict)
            or not isinstance(app_item.get("id"), str)
            or not isinstance(app_item.get("name"), str)
            or not isinstance(app_item.get("path"), str)
            or Path(app_item["path"]).suffix.lower() != ".exe"
        ):
            raise RuntimeError(f"{APPS_PATH} contains an invalid app entry")
    return apps


def _write_apps(apps):
    with APPS_LOCK:
        temporary_path = APPS_PATH.with_suffix(".tmp")
        temporary_path.write_text(
            json.dumps(apps, indent=2) + "\n",
            encoding="utf-8",
        )
        temporary_path.replace(APPS_PATH)


def _resolve_executable(path):
    candidate = Path(path).expanduser()
    if candidate.suffix.lower() != ".exe":
        raise HTTPException(status_code=400, detail="Solo se permiten archivos .exe")
    if candidate.is_absolute():
        if not candidate.is_file():
            raise HTTPException(status_code=400, detail="No se encontró el ejecutable")
        return str(candidate.resolve())
    resolved = shutil.which(path)
    if resolved is None:
        raise HTTPException(status_code=400, detail="No se encontró el ejecutable en PATH")
    return resolved


# 1. ESTADÍSTICAS DEL COMPUTADOR
def _collect_stats(cpu_interval):
    ram = psutil.virtual_memory()
    disco = psutil.disk_usage(os.path.abspath(os.sep))

    return {
        "cpu": psutil.cpu_percent(interval=cpu_interval),
        "ram": {
            "porcentaje": ram.percent,
            "usada_gb": round(ram.used / (1024 ** 3), 2),
            "total_gb": round(ram.total / (1024 ** 3), 2),
        },
        "hilos_activos": sum(
            p.info["num_threads"] or 0
            for p in psutil.process_iter(["num_threads"])
        ),
        "disco": {
            "porcentaje": disco.percent,
            "usado_gb": round(disco.used / (1024 ** 3), 2),
            "total_gb": round(disco.total / (1024 ** 3), 2),
        },
    }


@app.get("/stats", dependencies=[Depends(require_token)])
def get_stats():
    return _collect_stats(cpu_interval=0.2)


@app.websocket("/ws/stats")
async def websocket_stats(websocket: WebSocket):
    token = websocket.headers.get("x-token", "")
    if not secrets.compare_digest(token, SETTINGS["token"]):
        await websocket.close(code=1008, reason="Token inválido o ausente")
        return

    await websocket.accept()
    try:
        while True:
            data = await asyncio.to_thread(_collect_stats, None)
            await websocket.send_json(data)
            await asyncio.sleep(1)
    except WebSocketDisconnect:
        logger.info("Cliente móvil desconectado")


# 2. ABRIR APLICACIONES
@app.post("/action/open", dependencies=[Depends(require_token)])
def open_app(request: OpenRequest):
    app_item = next(
        (item for item in _read_apps() if item.get("id") == request.app),
        None,
    )
    if app_item is None:
        raise HTTPException(
            status_code=404,
            detail="Aplicación no encontrada",
        )

    try:
        subprocess.Popen([app_item["path"]])
        return {"mensaje": f"Abriendo {app_item['name']}"}

    except OSError as error:
        raise HTTPException(status_code=500, detail=str(error))


@app.get("/apps", dependencies=[Depends(require_token)])
def list_apps():
    return _read_apps()


@app.post("/apps", status_code=201, dependencies=[Depends(require_token)])
def add_app(request: AppCreateRequest):
    name = request.name.strip()
    if not name:
        raise HTTPException(status_code=400, detail="El nombre es obligatorio")
    with APPS_LOCK:
        app_item = {
            "id": uuid.uuid4().hex,
            "name": name,
            "path": _resolve_executable(request.path.strip()),
            "type": "app",
        }
        apps = _read_apps()
        if any(item.get("name", "").casefold() == name.casefold() for item in apps):
            raise HTTPException(
                status_code=409,
                detail="Ya existe una aplicación con ese nombre",
            )
        apps.append(app_item)
        _write_apps(apps)
        return app_item


@app.delete("/apps/{app_id}", dependencies=[Depends(require_token)])
def delete_app(app_id: str):
    with APPS_LOCK:
        apps = _read_apps()
        remaining = [item for item in apps if item.get("id") != app_id]
        if len(remaining) == len(apps):
            raise HTTPException(status_code=404, detail="Aplicación no encontrada")
        _write_apps(remaining)
        return {"mensaje": "Aplicación eliminada"}


# 3. CONTROL MULTIMEDIA (WINDOWS)
@app.post("/action/media", dependencies=[Depends(require_token)])
def media_control(request: MediaRequest):
    # Códigos de teclas multimedia de Windows
    VK_MEDIA_PLAY_PAUSE = 0xB3
    VK_VOLUME_UP = 0xAF
    VK_VOLUME_DOWN = 0xAE
    VK_VOLUME_MUTE = 0xAD
    VK_MEDIA_NEXT_TRACK = 0xB0
    VK_MEDIA_PREV_TRACK = 0xB1
    KEYEVENTF_KEYUP = 0x0002

    keys = {
        "play_pause": VK_MEDIA_PLAY_PAUSE,
        "volume_up": VK_VOLUME_UP,
        "volume_down": VK_VOLUME_DOWN,
        "volume_mute": VK_VOLUME_MUTE,
        "next_track": VK_MEDIA_NEXT_TRACK,
        "prev_track": VK_MEDIA_PREV_TRACK,
    }

    if request.action not in keys:
        raise HTTPException(
            status_code=400,
            detail="Acción multimedia no válida",
        )

    key = keys[request.action]

    ctypes.windll.user32.keybd_event(key, 0, 0, 0)
    ctypes.windll.user32.keybd_event(key, 0, KEYEVENTF_KEYUP, 0)

    return {"mensaje": f"Acción ejecutada: {request.action}"}


@app.post("/action/power", dependencies=[Depends(require_token)])
def power_control(request: PowerRequest):
    actions = {
        "lock": lambda: ctypes.windll.user32.LockWorkStation(),
        "sleep": lambda: ctypes.windll.powrprof.SetSuspendState(0, 0, 0),
        "shutdown": lambda: subprocess.Popen(["shutdown", "/s", "/t", "30"]),
        "restart": lambda: subprocess.Popen(["shutdown", "/r", "/t", "30"]),
        "cancel": lambda: subprocess.Popen(["shutdown", "/a"]),
    }
    action = actions.get(request.action)
    if action is None:
        raise HTTPException(status_code=400, detail="Acción de energía no válida")
    try:
        action()
    except (OSError, AttributeError) as error:
        raise HTTPException(status_code=500, detail=str(error))
    return {"mensaje": f"Acción de energía ejecutada: {request.action}"}