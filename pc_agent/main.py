import asyncio
import ctypes
import json
import logging
import os
import secrets
import subprocess
from pathlib import Path

import psutil
from fastapi import Depends, FastAPI, Header, HTTPException, WebSocket, WebSocketDisconnect
from pydantic import BaseModel

app = FastAPI(title="Pocket PC - Control del computador")
logger = logging.getLogger(__name__)

CONFIG_PATH = Path(__file__).with_name("config.json")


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


# Aplicaciones permitidas
APPS = {
    "calc": "calc.exe",
    "notepad": "notepad.exe",
}


# Modelos para recibir acciones
class OpenRequest(BaseModel):
    app: str


class MediaRequest(BaseModel):
    action: str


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
    app_name = request.app.lower()

    if app_name not in APPS:
        raise HTTPException(
            status_code=400,
            detail="Aplicación no permitida",
        )

    try:
        subprocess.Popen([APPS[app_name]])
        return {"mensaje": f"Abriendo {app_name}"}

    except OSError as error:
        raise HTTPException(status_code=500, detail=str(error))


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