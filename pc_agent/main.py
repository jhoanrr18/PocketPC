import asyncio
import ctypes
from contextlib import asynccontextmanager
import ipaddress
import io
import json
import logging
import mimetypes
import os
import re
import secrets
import shutil
import socket
import subprocess
import sys
import threading
import uuid
from pathlib import Path
from typing import Literal

import psutil
import pystray
import qrcode
import uvicorn
from PIL import Image, ImageDraw
from fastapi import (
    Depends,
    File,
    FastAPI,
    Header,
    HTTPException,
    UploadFile,
    WebSocket,
    WebSocketDisconnect,
)
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse, Response
from pydantic import (
    BaseModel,
    ConfigDict,
    Field,
    ValidationError,
    field_validator,
    model_validator,
)


@asynccontextmanager
async def agent_lifespan(application: FastAPI):
    logger.info("Token de acceso almacenado localmente en %s", CONFIG_PATH)
    logger.info("Ajustes de Pocket PC almacenados localmente en %s", SETTINGS_PATH)
    _load_app_settings()
    SCRIPTS_DIRECTORY.mkdir(parents=True, exist_ok=True)
    print_pairing_qr()
    yield


app = FastAPI(title="Pocket PC - Control del computador", lifespan=agent_lifespan)
logger = logging.getLogger(__name__)
WEB_ORIGIN_REGEX = (
    r"^http://(?:localhost|127\.0\.0\.1|"
    r"10\.\d{1,3}\.\d{1,3}\.\d{1,3}|"
    r"192\.168\.\d{1,3}\.\d{1,3}|"
    r"172\.(?:1[6-9]|2\d|3[01])\.\d{1,3}\.\d{1,3}):8080$"
)

app.add_middleware(
    CORSMiddleware,
    allow_origin_regex=WEB_ORIGIN_REGEX,
    allow_methods=["GET", "POST", "PUT", "DELETE"],
    allow_headers=["Content-Type", "X-Token"],
    allow_credentials=False,
)


def _data_directory():
    if getattr(sys, "frozen", False):
        return Path(sys.executable).resolve().parent
    return Path(__file__).resolve().parent


DATA_DIRECTORY = _data_directory()
CONFIG_PATH = DATA_DIRECTORY / "config.json"
APPS_PATH = DATA_DIRECTORY / "apps.json"
SCRIPTS_DIRECTORY = DATA_DIRECTORY / "scripts"
SETTINGS_PATH = DATA_DIRECTORY / "settings.json"
MEDIA_DIRECTORY = DATA_DIRECTORY / "media"
SCRIPT_EXTENSIONS = {".bat", ".ps1", ".py"}
APPS_LOCK = threading.RLock()
SETTINGS_LOCK = threading.RLock()
MEDIA_FILENAME_PATTERN = re.compile(
    r"^[0-9a-f]{32}\.(?:png|jpg|jpeg|webp|gif|mp4|webm)$"
)
IMAGE_EXTENSIONS = {".png", ".jpg", ".jpeg", ".webp", ".gif"}
VIDEO_EXTENSIONS = {".mp4", ".webm"}
MAX_IMAGE_UPLOAD_BYTES = 15 * 1024 * 1024
MAX_VIDEO_UPLOAD_BYTES = 30 * 1024 * 1024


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


def _local_ipv4_addresses():
    addresses = {
        address.address
        for interface_addresses in psutil.net_if_addrs().values()
        for address in interface_addresses
        if address.family == socket.AF_INET
        and not address.address.startswith(("127.", "169.254."))
    }
    return sorted(addresses)


def _system_network_status():
    tailscale_network = ipaddress.ip_network("100.64.0.0/10")
    local_addresses = set()
    tailscale_addresses = set()
    interfaces = psutil.net_if_addrs()
    interface_stats = psutil.net_if_stats()

    for interface, addresses in interfaces.items():
        stats = interface_stats.get(interface)
        if stats is None or not stats.isup:
            continue
        for address in addresses:
            if address.family != socket.AF_INET:
                continue
            try:
                parsed_address = ipaddress.ip_address(address.address)
            except ValueError:
                continue
            if parsed_address.is_loopback or parsed_address.is_link_local:
                continue
            if parsed_address in tailscale_network:
                tailscale_addresses.add(str(parsed_address))
            else:
                local_addresses.add(str(parsed_address))

    ordered_local_addresses = sorted(
        local_addresses,
        key=lambda address: int(ipaddress.ip_address(address)),
    )
    ordered_tailscale_addresses = sorted(
        tailscale_addresses,
        key=lambda address: int(ipaddress.ip_address(address)),
    )
    return {
        "local_ipv4": (
            ordered_local_addresses[0] if ordered_local_addresses else None
        ),
        "local_ipv4_addresses": ordered_local_addresses,
        "port": SETTINGS["port"],
        "tailscale_active": bool(ordered_tailscale_addresses),
        "tailscale_ipv4": (
            ordered_tailscale_addresses[0] if ordered_tailscale_addresses else None
        ),
    }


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
    if sys.stdout is None or not sys.stdout.isatty():
        logger.info("QR de emparejamiento omitido: la salida no es una terminal interactiva.")
        return

    for ip in addresses:
        try:
            print(f"\nEscanea este QR desde Pocket PC ({ip}:{SETTINGS['port']}):")
            _pairing_qr(ip).print_ascii(invert=True)
        except (UnicodeError, OSError):
            logger.warning("Consola sin soporte para QR. Usa Mostrar QR en Pocket PC.")
            return


# Modelos para recibir acciones
class OpenRequest(BaseModel):
    app: str


class MediaRequest(BaseModel):
    action: str


class AppCreateRequest(BaseModel):
    name: str = Field(min_length=1, max_length=64)
    path: str = Field(min_length=1, max_length=260)
    type: Literal["app", "script"] = "app"
    script_approved: bool = False


class PowerRequest(BaseModel):
    action: str


class SettingsModel(BaseModel):
    model_config = ConfigDict(extra="forbid", populate_by_name=True)


class ThemeSettings(SettingsModel):
    preset: Literal["neon", "pastel", "minimal", "simple", "oled", "custom"]
    colors: list[str] = Field(min_length=2, max_length=3)
    oled_mode: bool = Field(alias="oledMode")

    @field_validator("colors")
    @classmethod
    def validate_colors(cls, colors: list[str]) -> list[str]:
        if any(re.fullmatch(r"#[0-9a-fA-F]{6}", color) is None for color in colors):
            raise ValueError("Colors must be six-digit hexadecimal values")
        return colors


class BackgroundSettings(SettingsModel):
    background_type: Literal["none", "image", "gif", "video"] = Field(alias="type")
    filename: str | None = Field(
        default=None,
        pattern=MEDIA_FILENAME_PATTERN.pattern,
    )
    opacity: float = Field(ge=0, le=1)
    blur: float = Field(ge=0, le=30)

    @model_validator(mode="after")
    def validate_file_reference(self):
        if (self.background_type == "none") != (self.filename is None):
            raise ValueError("Background type and filename do not match")
        if self.filename is not None:
            extension = Path(self.filename).suffix.lower()
            expected_type = (
                "gif"
                if extension == ".gif"
                else "video"
                if extension in VIDEO_EXTENSIONS
                else "image"
            )
            if self.background_type != expected_type:
                raise ValueError("Background type does not match the file extension")
        return self


class AccessibilitySettings(SettingsModel):
    text_scale: float = Field(alias="textScale", ge=0.5, le=2)
    high_contrast: bool = Field(alias="highContrast")
    reduce_motion: bool = Field(alias="reduceMotion")
    haptics: bool


class WidgetSettings(SettingsModel):
    show_cpu: bool = Field(alias="showCpu")
    show_ram: bool = Field(alias="showRam")
    show_threads: bool = Field(alias="showThreads")
    show_disk: bool = Field(alias="showDisk")
    show_ping: bool = Field(alias="showPing")


class AppSettings(SettingsModel):
    theme: ThemeSettings = Field(
        default_factory=lambda: ThemeSettings(
            preset="neon",
            colors=["#00F5D4", "#70DAFF", "#081322"],
            oledMode=False,
        )
    )
    background: BackgroundSettings = Field(
        default_factory=lambda: BackgroundSettings(
            type="none",
            filename=None,
            opacity=0.45,
            blur=6.0,
        )
    )
    accessibility: AccessibilitySettings = Field(
        default_factory=lambda: AccessibilitySettings(
            textScale=1.0,
            highContrast=False,
            reduceMotion=False,
            haptics=True,
        )
    )
    pages: list[Literal["dashboard", "launcher", "media", "energy", "settings"]] = (
        Field(min_length=1)
    )
    widgets: WidgetSettings = Field(
        default_factory=lambda: WidgetSettings(
            showCpu=True,
            showRam=True,
            showThreads=True,
            showDisk=True,
            showPing=True,
        )
    )

    @field_validator("pages")
    @classmethod
    def validate_unique_pages(cls, pages: list[str]) -> list[str]:
        if len(pages) != len(set(pages)):
            raise ValueError("Pages must not contain duplicates")
        return pages


def _settings_dict(settings: AppSettings) -> dict:
    return settings.model_dump(mode="json", by_alias=True)


def _write_settings_unlocked(settings: dict) -> None:
    SETTINGS_PATH.parent.mkdir(parents=True, exist_ok=True)
    temporary_path = SETTINGS_PATH.with_name(
        f".{SETTINGS_PATH.name}.{uuid.uuid4().hex}.tmp"
    )
    try:
        temporary_path.write_text(
            json.dumps(settings, indent=2) + "\n",
            encoding="utf-8",
        )
        temporary_path.replace(SETTINGS_PATH)
    finally:
        temporary_path.unlink(missing_ok=True)


def _load_app_settings() -> dict:
    with SETTINGS_LOCK:
        try:
            data = json.loads(SETTINGS_PATH.read_text(encoding="utf-8"))
        except FileNotFoundError:
            settings = _settings_dict(
                AppSettings(
                    pages=[
                        "dashboard",
                        "launcher",
                        "media",
                        "energy",
                        "settings",
                    ]
                )
            )
            _write_settings_unlocked(settings)
            return settings
        except json.JSONDecodeError as error:
            raise RuntimeError(f"Invalid JSON in {SETTINGS_PATH}") from error

        try:
            return _settings_dict(AppSettings.model_validate(data))
        except ValidationError as error:
            raise RuntimeError(f"Invalid settings in {SETTINGS_PATH}") from error


def _save_app_settings(settings: dict) -> None:
    validated_settings = _settings_dict(AppSettings.model_validate(settings))
    with SETTINGS_LOCK:
        _write_settings_unlocked(validated_settings)


class SettingsConnectionManager:
    def __init__(self):
        self._phones: set[int] = set()
        self._clients: dict[
            int,
            tuple[asyncio.AbstractEventLoop, asyncio.Queue],
        ] = {}
        self._lock = threading.Lock()

    def register(self, websocket: WebSocket) -> tuple[int, asyncio.Queue]:
        client_id = id(websocket)
        queue = asyncio.Queue(maxsize=1)
        with self._lock:
            if websocket.headers.get("x-pocketpc-client") == "mobile":
                self._phones.add(client_id)
            self._clients[client_id] = (asyncio.get_running_loop(), queue)
        return client_id, queue

    def unregister(self, client_id: int) -> None:
        with self._lock:
            self._clients.pop(client_id, None)
            self._phones.discard(client_id)

    def phone_count(self) -> int:
        with self._lock:
            return len(self._phones)

    def broadcast(self, settings: dict) -> None:
        with self._lock:
            clients = list(self._clients.items())

        event = {"type": "settings_updated", "settings": settings}
        if clients:
            event.update(_collect_stats(cpu_interval=0))

        for client_id, (loop, queue) in clients:
            def enqueue_latest(target_queue=queue, payload=event):
                if target_queue.full():
                    target_queue.get_nowait()
                target_queue.put_nowait(payload)

            try:
                loop.call_soon_threadsafe(enqueue_latest)
            except RuntimeError:
                self.unregister(client_id)


SETTINGS_CONNECTIONS = SettingsConnectionManager()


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
        ):
            raise RuntimeError(f"{APPS_PATH} contains an invalid app entry")
        item_type = app_item.setdefault("type", "app")
        if not isinstance(item_type, str) or item_type not in {"app", "script"}:
            raise RuntimeError(f"{APPS_PATH} contains an invalid app entry")
        if item_type == "app":
            if Path(app_item["path"]).suffix.lower() != ".exe":
                raise RuntimeError(f"{APPS_PATH} contains an invalid app entry")
        else:
            try:
                _resolve_script(app_item["path"], must_exist=False)
            except HTTPException as error:
                raise RuntimeError(f"{APPS_PATH} contains an invalid script entry") from error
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


def _resolve_script(path, *, must_exist=True):
    if SCRIPTS_DIRECTORY.is_symlink():
        raise HTTPException(
            status_code=400,
            detail="La carpeta de scripts no puede ser un enlace simbólico.",
        )
    try:
        candidate = Path(path).expanduser().resolve(strict=must_exist)
        candidate.relative_to(SCRIPTS_DIRECTORY.resolve())
    except (OSError, RuntimeError, ValueError) as error:
        raise HTTPException(
            status_code=400,
            detail="Los scripts deben estar dentro de pc_agent/scripts.",
        ) from error

    if (
        (must_exist and not candidate.is_file())
        or (candidate.exists() and not candidate.is_file())
        or candidate.suffix.lower() not in SCRIPT_EXTENSIONS
    ):
        raise HTTPException(
            status_code=400,
            detail="Solo se permiten scripts .py, .bat o .ps1 aprobados.",
        )
    return str(candidate)


def _run_script(path):
    script_path = _resolve_script(path)
    suffix = Path(script_path).suffix.lower()
    working_directory = str(SCRIPTS_DIRECTORY.resolve())

    if suffix == ".py":
        python = shutil.which("python") or shutil.which("py")
        if python is None:
            raise HTTPException(status_code=503, detail="Python no está instalado.")
        command = [python, script_path]
        if Path(python).stem.lower() == "py":
            command.insert(1, "-3")
        subprocess.Popen(command, cwd=working_directory)
    elif suffix == ".ps1":
        powershell = shutil.which("powershell.exe") or shutil.which("powershell")
        if powershell is None:
            raise HTTPException(
                status_code=503,
                detail="Windows PowerShell no está disponible.",
            )
        subprocess.Popen(
            [
                powershell,
                "-NoLogo",
                "-NoProfile",
                "-NonInteractive",
                "-File",
                script_path,
            ],
            cwd=working_directory,
        )
    else:
        os.startfile(script_path)


def _discover_start_menu_apps():
    if os.name != "nt":
        return []

    script = r"""
$ErrorActionPreference = 'Stop'
$shell = New-Object -ComObject WScript.Shell
$roots = @(
  [Environment]::GetFolderPath('CommonPrograms'),
  [Environment]::GetFolderPath('Programs')
)
$items = foreach ($root in $roots) {
  if (Test-Path -LiteralPath $root) {
    Get-ChildItem -LiteralPath $root -Filter '*.lnk' -File -Recurse `
      -ErrorAction SilentlyContinue | ForEach-Object {
        $shortcut = $shell.CreateShortcut($_.FullName)
        $target = [Environment]::ExpandEnvironmentVariables($shortcut.TargetPath)
        if ([IO.Path]::GetExtension($target) -ieq '.exe') {
          [PSCustomObject]@{ name = $_.BaseName; path = $target }
        }
      }
  }
}
if ($null -eq $items) {
  Write-Output '[]'
} else {
  ConvertTo-Json -InputObject @($items) -Compress
}
"""
    try:
        result = subprocess.run(
            [
                "powershell.exe",
                "-NoLogo",
                "-NoProfile",
                "-NonInteractive",
                "-Command",
                script,
            ],
            capture_output=True,
            check=True,
            text=True,
            timeout=15,
        )
    except (OSError, subprocess.SubprocessError) as error:
        logger.exception("No se pudieron descubrir accesos directos del menú Inicio")
        raise HTTPException(
            status_code=503,
            detail="No se pudieron leer las aplicaciones del menú Inicio.",
        ) from error

    try:
        items = json.loads(result.stdout or "[]")
    except json.JSONDecodeError as error:
        raise RuntimeError("PowerShell devolvió una lista de accesos no válida") from error
    if isinstance(items, dict):
        items = [items]
    if not isinstance(items, list):
        raise RuntimeError("PowerShell devolvió una lista de accesos no válida")

    discovered = []
    seen_paths = set()
    for item in items:
        if not isinstance(item, dict):
            continue
        name, path = item.get("name"), item.get("path")
        if not isinstance(name, str) or not isinstance(path, str):
            continue
        executable = Path(path).expanduser()
        if executable.suffix.lower() != ".exe" or not executable.is_file():
            continue
        resolved_path = str(executable.resolve())
        key = resolved_path.casefold()
        if key in seen_paths:
            continue
        seen_paths.add(key)
        discovered.append(
            {
                "id": uuid.uuid5(uuid.NAMESPACE_URL, key).hex,
                "name": name,
                "type": "app",
                "path": resolved_path,
            }
        )
    return discovered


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


@app.get("/system/network", dependencies=[Depends(require_token)])
def get_system_network():
    try:
        return _system_network_status()
    except (OSError, psutil.Error) as error:
        logger.exception("No se pudo consultar el estado de red")
        raise HTTPException(
            status_code=503,
            detail="No se pudo consultar el estado de red.",
        ) from error


@app.get("/system/ping", dependencies=[Depends(require_token)])
def ping_system():
    return {"pong": True}


@app.get("/system/pairing-qr", dependencies=[Depends(require_token)])
def get_pairing_qr():
    network = _system_network_status()
    local_ip = network["local_ipv4"]
    if local_ip is None:
        raise HTTPException(
            status_code=503,
            detail="No hay una dirección IPv4 local disponible para emparejar.",
        )

    image = _pairing_qr(local_ip).make_image(fill_color="black", back_color="white")
    output = io.BytesIO()
    image.save(output, format="PNG")
    return Response(content=output.getvalue(), media_type="image/png")


@app.post("/system/open-scripts", dependencies=[Depends(require_token)])
def open_scripts_directory():
    if os.name != "nt":
        raise HTTPException(
            status_code=501,
            detail="Abrir la carpeta de scripts solo está disponible en Windows.",
        )
    if SCRIPTS_DIRECTORY.is_symlink() or not SCRIPTS_DIRECTORY.is_dir():
        raise HTTPException(
            status_code=404,
            detail="La carpeta pc_agent/scripts no existe.",
        )
    try:
        startfile = getattr(os, "startfile", None)
        if startfile is None:
            raise OSError("El Explorador de Windows no está disponible.")
        startfile(str(SCRIPTS_DIRECTORY))
    except OSError as error:
        logger.exception("No se pudo abrir la carpeta de scripts")
        raise HTTPException(
            status_code=500,
            detail="No se pudo abrir la carpeta de scripts.",
        ) from error
    return {"message": "Carpeta de scripts abierta."}


def _media_path(filename: str) -> Path:
    if MEDIA_FILENAME_PATTERN.fullmatch(filename) is None:
        raise HTTPException(status_code=400, detail="Nombre de archivo multimedia no válido")
    return MEDIA_DIRECTORY / filename


@app.get("/settings", dependencies=[Depends(require_token)])
def get_app_settings():
    return _load_app_settings()


@app.put("/settings", dependencies=[Depends(require_token)])
def update_app_settings(settings: AppSettings):
    settings_data = _settings_dict(settings)
    background_filename = settings_data["background"]["filename"]

    try:
        with SETTINGS_LOCK:
            if (
                background_filename is not None
                and not _media_path(background_filename).is_file()
            ):
                raise HTTPException(
                    status_code=400,
                    detail="No se encontró el fondo multimedia",
                )
            _save_app_settings(settings_data)
    except OSError as error:
        logger.exception("No se pudieron guardar los ajustes")
        raise HTTPException(
            status_code=500,
            detail="No se pudieron guardar los ajustes.",
        ) from error

    SETTINGS_CONNECTIONS.broadcast(settings_data)
    return settings_data


@app.post("/settings/background", dependencies=[Depends(require_token)])
async def upload_background(file: UploadFile = File(...)):
    original_name = file.filename or ""
    extension = Path(original_name).suffix.lower()
    if extension not in IMAGE_EXTENSIONS | VIDEO_EXTENSIONS:
        await file.close()
        raise HTTPException(
            status_code=415,
            detail="Formato no permitido. Usa PNG, JPG, WEBP, GIF, MP4 o WEBM.",
        )

    background_type = (
        "gif"
        if extension == ".gif"
        else "video"
        if extension in VIDEO_EXTENSIONS
        else "image"
    )
    max_bytes = (
        MAX_VIDEO_UPLOAD_BYTES
        if background_type == "video"
        else MAX_IMAGE_UPLOAD_BYTES
    )
    MEDIA_DIRECTORY.mkdir(parents=True, exist_ok=True)
    file_id = uuid.uuid4().hex
    filename = f"{file_id}{extension}"
    temporary_path = MEDIA_DIRECTORY / f".{file_id}.upload"
    final_path = _media_path(filename)
    size = 0

    try:
        with temporary_path.open("xb") as destination:
            while chunk := await file.read(1024 * 1024):
                size += len(chunk)
                if size > max_bytes:
                    raise HTTPException(
                        status_code=413,
                        detail="El archivo supera el tamaño máximo permitido.",
                    )
                destination.write(chunk)
        if size == 0:
            raise HTTPException(status_code=400, detail="El archivo está vacío.")
        temporary_path.replace(final_path)
    except OSError as error:
        logger.exception("No se pudo guardar el fondo multimedia")
        raise HTTPException(
            status_code=500,
            detail="No se pudo guardar el fondo multimedia.",
        ) from error
    finally:
        await file.close()
        temporary_path.unlink(missing_ok=True)

    try:
        with SETTINGS_LOCK:
            settings_data = _load_app_settings()
            previous_filename = settings_data["background"]["filename"]
            settings_data["background"]["type"] = background_type
            settings_data["background"]["filename"] = filename
            _save_app_settings(settings_data)
    except OSError as error:
        final_path.unlink(missing_ok=True)
        logger.exception("No se pudieron guardar los ajustes del fondo")
        raise HTTPException(
            status_code=500,
            detail="No se pudieron guardar los ajustes del fondo.",
        ) from error

    if previous_filename and previous_filename != filename:
        try:
            _media_path(previous_filename).unlink(missing_ok=True)
        except OSError:
            logger.exception("No se pudo eliminar el fondo multimedia anterior")

    SETTINGS_CONNECTIONS.broadcast(settings_data)
    return settings_data


@app.delete("/settings/background", dependencies=[Depends(require_token)])
def delete_background():
    with SETTINGS_LOCK:
        settings_data = _load_app_settings()
        previous_filename = settings_data["background"]["filename"]
        previous_path = (
            _media_path(previous_filename) if previous_filename is not None else None
        )
        tombstone_path = None
        if previous_path is not None and previous_path.exists():
            tombstone_path = MEDIA_DIRECTORY / f".{uuid.uuid4().hex}.deleting"
            try:
                previous_path.replace(tombstone_path)
            except OSError as error:
                logger.exception("No se pudo preparar la eliminación del fondo")
                raise HTTPException(
                    status_code=500,
                    detail="No se pudo eliminar el fondo multimedia.",
                ) from error

        settings_data["background"]["type"] = "none"
        settings_data["background"]["filename"] = None
        try:
            _save_app_settings(settings_data)
        except OSError as error:
            logger.exception("No se pudieron guardar los ajustes sin fondo")
            if tombstone_path is not None and previous_path is not None:
                try:
                    tombstone_path.replace(previous_path)
                except OSError as rollback_error:
                    logger.exception("No se pudo restaurar el archivo de fondo")
                    raise HTTPException(
                        status_code=500,
                        detail="No se pudieron guardar los ajustes ni restaurar el fondo.",
                    ) from rollback_error
            raise HTTPException(
                status_code=500,
                detail="No se pudieron guardar los ajustes sin fondo.",
            ) from error

        if tombstone_path is not None:
            try:
                tombstone_path.unlink()
            except OSError as error:
                logger.exception("No se pudo eliminar el archivo de fondo")
                raise HTTPException(
                    status_code=500,
                    detail="Los ajustes se actualizaron, pero no se pudo borrar el archivo.",
                ) from error

    SETTINGS_CONNECTIONS.broadcast(settings_data)
    return settings_data


@app.get("/media/{filename}", dependencies=[Depends(require_token)])
def get_media(filename: str):
    media_path = _media_path(filename)
    if not media_path.is_file():
        raise HTTPException(status_code=404, detail="Archivo multimedia no encontrado")
    return FileResponse(
        media_path,
        filename=filename,
        media_type=mimetypes.guess_type(filename)[0] or "application/octet-stream",
    )


@app.websocket("/ws/stats")
async def websocket_stats(websocket: WebSocket):
    origin = websocket.headers.get("origin")
    if origin is not None and re.fullmatch(WEB_ORIGIN_REGEX, origin) is None:
        await websocket.close(code=1008, reason="Origen no permitido")
        return

    subprotocols = [
        value.strip()
        for value in websocket.headers.get("sec-websocket-protocol", "").split(",")
    ]
    token = websocket.headers.get("x-token", "")
    if not token:
        token = next(
            (
                protocol.removeprefix("pocketpc-auth.")
                for protocol in subprotocols
                if protocol.startswith("pocketpc-auth.")
            ),
            "",
        )
    if not secrets.compare_digest(token, SETTINGS["token"]):
        await websocket.close(code=1008, reason="Token inválido o ausente")
        return

    await websocket.accept(subprotocol="pocketpc" if "pocketpc" in subprotocols else None)
    client_id, settings_queue = SETTINGS_CONNECTIONS.register(websocket)
    try:
        while True:
            try:
                data = await asyncio.wait_for(settings_queue.get(), timeout=1)
            except asyncio.TimeoutError:
                data = await asyncio.to_thread(_collect_stats, None)
            if websocket.headers.get("x-pocketpc-client") == "desktop":
                data = {**data, "phones": SETTINGS_CONNECTIONS.phone_count()}
            await websocket.send_json(data)
    except WebSocketDisconnect:
        logger.info("Cliente móvil desconectado")
    finally:
        SETTINGS_CONNECTIONS.unregister(client_id)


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
        if app_item.get("type", "app") == "script":
            _run_script(app_item["path"])
        else:
            subprocess.Popen([app_item["path"]])
        return {"mensaje": f"Abriendo {app_item['name']}"}
    except OSError as error:
        raise HTTPException(status_code=500, detail=str(error)) from error


@app.get("/apps", dependencies=[Depends(require_token)])
def list_apps():
    return _read_apps()


@app.get("/discover", dependencies=[Depends(require_token)])
def discover_apps():
    SCRIPTS_DIRECTORY.mkdir(parents=True, exist_ok=True)
    discovered = _discover_start_menu_apps()
    for script in sorted(SCRIPTS_DIRECTORY.iterdir(), key=lambda path: path.name.casefold()):
        if not script.is_file():
            continue
        try:
            path = _resolve_script(str(script))
        except HTTPException:
            logger.warning("Se omitió un script no válido en %s", script)
            continue
        discovered.append(
            {
                "id": uuid.uuid5(uuid.NAMESPACE_URL, path.casefold()).hex,
                "name": script.stem,
                "type": "script",
                "path": path,
            }
        )
    registered_paths = {item["path"].casefold() for item in _read_apps()}
    return sorted(
        [
            item
            for item in discovered
            if item["path"].casefold() not in registered_paths
        ],
        key=lambda item: (item["type"], item["name"].casefold()),
    )


@app.post("/apps", status_code=201, dependencies=[Depends(require_token)])
def add_app(request: AppCreateRequest):
    name = request.name.strip()
    if not name:
        raise HTTPException(status_code=400, detail="El nombre es obligatorio")
    if request.type == "script" and not request.script_approved:
        raise HTTPException(
            status_code=400,
            detail="Los scripts requieren aprobación explícita.",
        )
    with APPS_LOCK:
        app_item = {
            "id": uuid.uuid4().hex,
            "name": name,
            "path": (
                _resolve_script(request.path.strip())
                if request.type == "script"
                else _resolve_executable(request.path.strip())
            ),
            "type": request.type,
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


def _create_tray_image():
    image = Image.new("RGBA", (64, 64), (15, 23, 42, 255))
    draw = ImageDraw.Draw(image)
    draw.rounded_rectangle(
        (8, 8, 56, 56),
        radius=10,
        fill=(59, 130, 246, 255),
    )
    draw.rounded_rectangle(
        (17, 18, 47, 40),
        radius=3,
        outline=(255, 255, 255, 255),
        width=3,
    )
    draw.line((24, 47, 40, 47), fill=(255, 255, 255, 255), width=3)
    draw.line((32, 40, 32, 47), fill=(255, 255, 255, 255), width=3)
    return image


def _toggle_console():
    if os.name != "nt":
        raise RuntimeError("La consola solo puede alternarse en Windows.")
    window = ctypes.windll.kernel32.GetConsoleWindow()
    if not window:
        raise RuntimeError("No se encontró una ventana de consola.")
    visible = ctypes.windll.user32.IsWindowVisible(window)
    ctypes.windll.user32.ShowWindow(window, 0 if visible else 5)


def _open_scripts_directory():
    if os.name != "nt":
        raise RuntimeError("La carpeta de scripts solo puede abrirse en Windows.")
    SCRIPTS_DIRECTORY.mkdir(parents=True, exist_ok=True)
    os.startfile(str(SCRIPTS_DIRECTORY))


def _show_tray_error(message):
    logger.error("%s", message)
    if os.name == "nt":
        ctypes.windll.user32.MessageBoxW(None, message, "Pocket PC", 0x10)


def _toggle_console_from_menu(icon, item):
    try:
        _toggle_console()
    except (AttributeError, OSError, RuntimeError) as error:
        _show_tray_error(f"No se pudo alternar la consola: {error}")


def _open_scripts_from_menu(icon, item):
    try:
        _open_scripts_directory()
    except (OSError, RuntimeError) as error:
        _show_tray_error(f"No se pudo abrir la carpeta de scripts: {error}")


def _exit_from_menu(icon, item, server):
    server.should_exit = True
    icon.stop()


def _wait_for_server_startup(server, server_thread):
    while server_thread.is_alive() and not server.started:
        server_thread.join(timeout=0.05)
    if not server.started:
        server_thread.join()
        raise RuntimeError("El servidor Uvicorn no pudo iniciar.")


def run_with_tray():
    server = uvicorn.Server(
        uvicorn.Config(
            app,
            host=SETTINGS["host"],
            port=SETTINGS["port"],
            log_level="info",
        )
    )
    server_thread = threading.Thread(
        target=server.run,
        name="pocket-pc-api",
    )
    icon = pystray.Icon(
        "Pocket PC",
        _create_tray_image(),
        "Pocket PC",
        menu=pystray.Menu(
            pystray.MenuItem("Mostrar / ocultar consola", _toggle_console_from_menu),
            pystray.MenuItem("Abrir carpeta de scripts", _open_scripts_from_menu),
            pystray.MenuItem(
                "Salir",
                lambda icon, item: _exit_from_menu(icon, item, server),
            ),
        ),
    )

    server_thread.start()
    try:
        _wait_for_server_startup(server, server_thread)
        icon.run()
    finally:
        server.should_exit = True
        server_thread.join()


if __name__ == "__main__":
    run_with_tray()