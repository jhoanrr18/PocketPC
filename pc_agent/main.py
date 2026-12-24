import asyncio
import anyio
import base64
import collections
import ctypes
from contextlib import asynccontextmanager
import datetime
import hashlib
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
import struct
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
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
    Request,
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

if __package__:
    from . import cactus_ai, usb_monitor, voice
else:
    import cactus_ai, usb_monitor, voice

# --- Música en vivo: dependencias opcionales ---------------------------------
# Todas son opcionales. Si alguna falta, el agente sigue funcionando y devuelve
# datos vacíos (arreglo de ceros / metadatos no disponibles) en vez de fallar.
try:
    import numpy as _numpy
except Exception:  # noqa: BLE001 - numpy puede no estar instalado
    _numpy = None

try:
    import pyaudiowpatch as _pyaudio
except Exception:  # noqa: BLE001 - pyaudiowpatch puede no estar instalado
    _pyaudio = None

try:
    import soundcard as _soundcard
except Exception:  # noqa: BLE001 - soundcard puede no estar instalado
    _soundcard = None

_media_control = None
for _media_control_name in (
    "winsdk.windows.media.control",
    "winrt.windows.media.control",
):
    try:
        _media_control = __import__(_media_control_name, fromlist=["*"])
        break
    except Exception:  # noqa: BLE001 - winsdk/winrt pueden no estar instalados
        _media_control = None

_media_streams = None
for _media_streams_name in (
    "winsdk.windows.storage.streams",
    "winrt.windows.storage.streams",
):
    try:
        _media_streams = __import__(_media_streams_name, fromlist=["*"])
        break
    except Exception:  # noqa: BLE001
        _media_streams = None


@asynccontextmanager
async def agent_lifespan(application: FastAPI):
    logger.info("Token de acceso almacenado localmente en %s", CONFIG_PATH)
    logger.info("Ajustes de Pocket PC almacenados localmente en %s", SETTINGS_PATH)
    _load_app_settings()
    SCRIPTS_DIRECTORY.mkdir(parents=True, exist_ok=True)
    print_pairing_qr()
    monitor = usb_monitor.Monitor(SETTINGS["port"])
    if SETTINGS.get("usb_auto_connect", True):
        monitor.start()
    try:
        yield
    finally:
        monitor.stop()
        if monitor.is_alive():
            await asyncio.to_thread(monitor.join, 1)


app = FastAPI(title="Pocket PC - Control del computador", lifespan=agent_lifespan)
logger = logging.getLogger(__name__)


class _AgentLogBuffer(logging.Handler):
    """Guarda los últimos eventos del agente para verlos en la consola del escritorio."""

    def __init__(self, capacity: int = 200):
        super().__init__(level=logging.INFO)
        self._records: collections.deque = collections.deque(maxlen=capacity)
        self._lock = threading.Lock()

    def emit(self, record: logging.LogRecord) -> None:
        try:
            message = record.getMessage()
        except Exception:  # noqa: BLE001 - registrar un evento nunca debe romper el agente
            return
        entry = {
            "time": datetime.datetime.fromtimestamp(record.created).strftime(
                "%H:%M:%S"
            ),
            "level": record.levelname,
            "logger": record.name,
            "message": message,
        }
        with self._lock:
            self._records.append(entry)

    def snapshot(self) -> list[dict]:
        with self._lock:
            return list(self._records)


LOG_BUFFER = _AgentLogBuffer()
logging.getLogger().addHandler(LOG_BUFFER)
if logging.getLogger().level > logging.INFO:
    logging.getLogger().setLevel(logging.INFO)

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
SCRIPT_EXTENSIONS = {".bat", ".cmd", ".ps1", ".py"}
PROGRAM_EXTENSIONS = {
    ".exe",
    ".lnk",
    ".url",
    ".bat",
    ".cmd",
    ".ps1",
    ".py",
    ".com",
    ".msc",
}
BROWSE_MAX_ENTRIES = 800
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

app.include_router(
    cactus_ai.router,
    dependencies=[Depends(require_token), Depends(cactus_ai.local_only)],
)



def _local_ipv4_addresses():
    network = _system_network_status()
    addresses = network["local_ipv4_addresses"].copy()
    if network["tailscale_ipv4"]:
        addresses.append(network["tailscale_ipv4"])
    return addresses


def _preferred_ipv4():
    # A UDP connect selects the source address without sending a datagram.
    try:
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
            probe.connect(("192.0.2.1", 9))
            return probe.getsockname()[0]
    except OSError:
        return None


def _system_network_status():
    tailscale_network = ipaddress.ip_network("100.64.0.0/10")
    preferred = _preferred_ipv4()
    usb_addresses = set()
    virtual_addresses = set()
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
            if parsed_address.is_loopback or parsed_address.is_link_local or parsed_address.is_unspecified:
                continue
            if parsed_address in tailscale_network:
                tailscale_addresses.add(str(parsed_address))
            else:
                local_addresses.add(str(parsed_address))
                if usb_monitor.is_tether(interface):
                    usb_addresses.add(str(parsed_address))
                if interface.casefold().startswith(("vethernet", "vmware", "virtualbox", "docker", "vboxnet")):
                    virtual_addresses.add(str(parsed_address))

    ordered_local_addresses = sorted(
        local_addresses,
        key=lambda address: (
            address != preferred,
            address in virtual_addresses,
            int(ipaddress.ip_address(address)),
        ),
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
        "usb_ipv4_addresses": sorted(usb_addresses),
        **usb_monitor.status(),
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
    seconds: int | None = Field(default=None, ge=1, le=86400)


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
    keep_screen_on: bool = Field(default=False, alias="keepScreenOn")
    orientation: Literal["auto", "portrait", "landscape"] = "auto"
    touch_density: Literal["compact", "normal", "large"] = Field(
        default="normal", alias="touchDensity"
    )
    confirm_power: bool = Field(default=True, alias="confirmPower")
    click_sound: bool = Field(default=False, alias="clickSound")


class WidgetSettings(SettingsModel):
    show_cpu: bool = Field(alias="showCpu")
    show_ram: bool = Field(alias="showRam")
    show_threads: bool = Field(alias="showThreads")
    show_disk: bool = Field(alias="showDisk")
    show_ping: bool = Field(alias="showPing")


class IntegrationSettings(SettingsModel):
    """Credenciales y puertos opcionales para las integraciones locales."""

    discord_client_id: str = Field(default="", alias="discordClientId", max_length=64)
    obs_port: int = Field(default=4455, alias="obsPort", ge=1, le=65535)
    obs_password: str = Field(default="", alias="obsPassword", max_length=128)
    steam_id: str = Field(default="", alias="steamId", max_length=64)
    steam_api_key: str = Field(default="", alias="steamApiKey", max_length=128)


class MediaSettings(SettingsModel):
    """Ajustes del módulo de música en vivo y de los efectos reactivos."""

    show_now_playing: bool = Field(default=True, alias="showNowPlaying")
    reactive_margins: bool = Field(default=False, alias="reactiveMargins")
    margin_style: Literal["waves", "bars", "pulse"] = Field(
        default="waves", alias="marginStyle"
    )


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
            keepScreenOn=False,
            orientation="auto",
            touchDensity="normal",
            confirmPower=True,
            clickSound=False,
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
    integrations: IntegrationSettings = Field(default_factory=IntegrationSettings)
    media: MediaSettings = Field(default_factory=MediaSettings)

    @field_validator("pages")
    @classmethod
    def validate_unique_pages(cls, pages: list[str]) -> list[str]:
        if len(pages) != len(set(pages)):
            raise ValueError("Pages must not contain duplicates")
        return pages


def _settings_dict(settings: AppSettings) -> dict:
    return settings.model_dump(mode="json", by_alias=True)


def _replace_json(source: Path, destination: Path):
    # Windows can briefly lock a newly written file before the atomic rename.
    for attempt in range(5):
        try:
            source.replace(destination)
            return
        except PermissionError:
            if os.name != "nt" or attempt == 4:
                raise
            time.sleep(0.025 * (2 ** attempt))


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
        _replace_json(temporary_path, SETTINGS_PATH)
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
        if item_type == "script":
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
        _replace_json(temporary_path, APPS_PATH)


def _resolve_launchable(path):
    candidate = Path(path).expanduser()
    if candidate.is_absolute():
        if not candidate.is_file():
            raise HTTPException(status_code=400, detail="No se encontró el archivo")
        return str(candidate.resolve())
    resolved = shutil.which(path)
    if resolved is None:
        raise HTTPException(status_code=400, detail="No se encontró el archivo en PATH")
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
            detail="Solo se permiten scripts .py, .bat, .cmd o .ps1 aprobados.",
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


def _program_roots():
    for variable in ("ProgramData", "APPDATA"):
        if base := os.environ.get(variable):
            yield "start_menu", Path(base) / "Microsoft/Windows/Start Menu/Programs"
    for variable in ("USERPROFILE", "PUBLIC"):
        if base := os.environ.get(variable):
            yield "desktop", Path(base) / "Desktop"
    if os.name == "nt":
        import winreg
        key = r"Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders"
        try:
            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, key) as folders:
                desktop = winreg.QueryValueEx(folders, "Desktop")[0]
                yield "desktop", Path(os.path.expandvars(desktop))
        except OSError:
            pass
    yield "scripts", SCRIPTS_DIRECTORY


INDEXER = (Path(sys._MEIPASS) if getattr(sys, "frozen", False) else
           Path(__file__).parent / "native/target/release") / "pocketpc-index.exe"


def _native_index(roots):
    if not INDEXER.is_file():
        return None
    try:
        data = "".join(f"{source}\t{path}\n" for source, path in roots)
        result = subprocess.run(
            [str(INDEXER)], input=data.encode("utf-8"), capture_output=True,
            timeout=8, check=True, creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
        )
        fields = result.stdout.decode("utf-8").split("\0")
        if fields.pop() or len(fields) % 3:
            raise ValueError("Incomplete index")
        return list(zip(*[iter(fields)] * 3))
    except (OSError, ValueError, subprocess.SubprocessError):
        logger.warning("Native index unavailable, using Python.")
        return None


def _scan_programs():
    rows = _native_index(_program_roots())
    if rows is None:
        return _python_programs()
    programs = [{"name": name, "path": path, "source": source, "ext": Path(path).suffix.lower()}
                for source, path, name in rows]
    return sorted(programs, key=lambda p: (p["name"].casefold(), p["path"].casefold()))


def _python_programs():
    programs = {}
    for source, root in _program_roots():
        for directory, folders, files in os.walk(root):
            if source == "desktop":
                folders.clear()
            else:
                folders[:] = [f for f in folders if not os.path.isjunction(os.path.join(directory, f))]
            for filename in files:
                path = Path(directory) / filename
                ext = path.suffix.lower()
                if source == "start_menu" and ext != ".lnk":
                    continue
                if source == "desktop" and ext not in PROGRAM_EXTENSIONS:
                    continue
                if path.is_symlink() or not path.is_file():
                    continue
                programs[str(path).casefold()] = {
                    "name": path.stem, "path": str(path), "ext": ext, "source": source,
                }
    return sorted(programs.values(), key=lambda p: (p["name"].casefold(), p["path"].casefold()))


def _program_type(suffix):
    return "script" if suffix.lower() in SCRIPT_EXTENSIONS else "app"


def _is_inside_scripts(path):
    try:
        Path(path).resolve().relative_to(SCRIPTS_DIRECTORY.resolve())
        return True
    except (OSError, ValueError):
        return False


def _entry_type(path, is_dir, suffix):
    if is_dir:
        return "dir"
    if suffix and suffix in SCRIPT_EXTENSIONS and _is_inside_scripts(path):
        return "script"
    return "app"


def _env_dir(variable, *parts):
    value = os.environ.get(variable)
    if not value:
        return None
    return Path(value).joinpath(*parts)


def _browse_roots():
    home = Path.home()
    candidates = [
        ("Escritorio", home / "Desktop"),
        ("Escritorio público", _env_dir("PUBLIC", "Desktop")),
        ("Menú Inicio", _env_dir("APPDATA", "Microsoft", "Windows", "Start Menu", "Programs")),
        ("pc_agent/scripts", SCRIPTS_DIRECTORY),
        ("Descargas", home / "Downloads"),
        ("Documentos", home / "Documents"),
        ("Inicio", home),
    ]
    roots = []
    seen_paths = set()
    for name, path in candidates:
        if path is None:
            continue
        try:
            if not path.is_dir():
                continue
        except OSError:
            continue
        key = str(path).casefold()
        if key in seen_paths:
            continue
        seen_paths.add(key)
        roots.append(
            {
                "name": name,
                "path": str(path),
                "is_dir": True,
                "ext": "",
                "type": "dir",
            }
        )
    return roots


def _launch_app_path(path):
    if os.name == "nt":
        startfile = getattr(os, "startfile", None)
        if startfile is None:
            raise OSError("El shell de Windows no está disponible.")
        startfile(path)
    else:
        subprocess.Popen([path])


# 1. ESTADÍSTICAS DEL COMPUTADOR
def _power_status():
    """Tiempo encendido y estado de batería para la pantalla de Energía."""
    status = {
        "uptime_seconds": 0,
        "has_battery": False,
        "battery_percent": None,
        "plugged": None,
    }
    try:
        status["uptime_seconds"] = max(0, int(time.time() - psutil.boot_time()))
    except (OSError, psutil.Error):
        pass
    try:
        battery = psutil.sensors_battery()
    except (RuntimeError, NotImplementedError, psutil.Error):
        battery = None
    if battery is not None:
        status["has_battery"] = True
        status["battery_percent"] = int(battery.percent)
        status["plugged"] = bool(battery.power_plugged)
    return status


class _PerformanceInfo(ctypes.Structure):
    # PERFORMANCE_INFORMATION in psapi.h
    _fields_ = [
        ("cb", ctypes.c_uint32),
        ("pages", ctypes.c_size_t * 10),
        ("handles", ctypes.c_uint32),
        ("processes", ctypes.c_uint32),
        ("threads", ctypes.c_uint32),
    ]


def _thread_count():
    if os.name == "nt":
        info = _PerformanceInfo()
        info.cb = ctypes.sizeof(info)
        if ctypes.windll.psapi.GetPerformanceInfo(ctypes.byref(info), info.cb):
            return info.threads
    return sum(p.info["num_threads"] or 0 for p in psutil.process_iter(["num_threads"]))


def _collect_stats(cpu_interval):
    ram = psutil.virtual_memory()
    disco = psutil.disk_usage(os.path.abspath(os.sep))

    return {
        **usb_monitor.status(),
        "cpu": psutil.cpu_percent(interval=cpu_interval),
        "ram": {
            "porcentaje": ram.percent,
            "usada_gb": round(ram.used / (1024 ** 3), 2),
            "total_gb": round(ram.total / (1024 ** 3), 2),
        },
        "hilos_activos": _thread_count(),
        "disco": {
            "porcentaje": disco.percent,
            "usado_gb": round(disco.used / (1024 ** 3), 2),
            "total_gb": round(disco.total / (1024 ** 3), 2),
        },
        "power": _power_status(),
    }


@app.get("/stats", dependencies=[Depends(require_token)])
def get_stats():
    return _collect_stats(cpu_interval=0.2)


PROCESS_SAMPLE_INTERVAL = 0.1


_process_lock = threading.Lock()
_process_sample = None
_process_rows = []


def _sample_processes():
    snapshot = {}
    for process in psutil.process_iter(["name", "memory_info", "cpu_times", "create_time"]):
        info = process.info
        memory, cpu = info["memory_info"], info["cpu_times"]
        if memory is None or cpu is None:
            continue
        key = (process.pid, info["create_time"])
        snapshot[key] = (cpu.user + cpu.system, memory.rss, info["name"])
    return time.monotonic(), snapshot


def _top_processes(limit=8):
    """Share a sample across devices and compare CPU time over the polling interval."""
    global _process_sample, _process_rows
    with _process_lock:
        if _process_sample and time.monotonic() - _process_sample[0] < 4:
            rows = _process_rows
        else:
            previous = _process_sample
            if not previous or time.monotonic() - previous[0] > 30:
                previous = _sample_processes()
                time.sleep(PROCESS_SAMPLE_INTERVAL)
            current = _sample_processes()
            interval = max(0.001, current[0] - previous[0]) * (psutil.cpu_count() or 1)
            rows = []
            for key, (cpu, rss, name) in current[1].items():
                pid = key[0]
                if pid == 0:
                    continue
                old_cpu = previous[1][key][0] if key in previous[1] else cpu
                rows.append({
                    "pid": pid,
                    "name": name or f"PID {pid}",
                    "cpu": round(min(100, max(0, cpu - old_cpu) * 100 / interval), 1),
                    "ram_mb": round(rss / (1024 ** 2), 1),
                })
            _process_sample, _process_rows = current, rows
    by_cpu = sorted(rows, key=lambda row: row["cpu"], reverse=True)[:limit]
    by_ram = sorted(rows, key=lambda row: row["ram_mb"], reverse=True)[:limit]
    merged = {row["pid"]: row for row in by_cpu + by_ram}
    return sorted(
        merged.values(),
        key=lambda row: (row["cpu"], row["ram_mb"]),
        reverse=True,
    )


@app.get("/processes", dependencies=[Depends(require_token)])
def get_processes():
    try:
        return _top_processes()
    except psutil.Error as error:
        logger.exception("No se pudieron leer los procesos")
        raise HTTPException(
            status_code=503,
            detail="No se pudieron leer los procesos del sistema.",
        ) from error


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


@app.get("/system/scripts", dependencies=[Depends(require_token)])
def list_scripts():
    SCRIPTS_DIRECTORY.mkdir(parents=True, exist_ok=True)
    items = []
    for script in sorted(SCRIPTS_DIRECTORY.iterdir(), key=lambda p: p.name.casefold()):
        if script.is_file() and script.suffix.lower() in SCRIPT_EXTENSIONS:
            items.append({"name": script.name, "path": str(script)})
    return {"items": items}


def _media_path(filename: str) -> Path:
    if MEDIA_FILENAME_PATTERN.fullmatch(filename) is None:
        raise HTTPException(status_code=400, detail="Nombre de archivo multimedia no válido")
    return MEDIA_DIRECTORY / filename


@app.get("/settings", dependencies=[Depends(require_token)])
def get_app_settings():
    return _load_app_settings()


@app.get("/settings/backgrounds", dependencies=[Depends(require_token)])
def list_backgrounds():
    """Fondos multimedia disponibles en el PC y el que está activo."""
    MEDIA_DIRECTORY.mkdir(parents=True, exist_ok=True)
    try:
        files = sorted(
            path.name
            for path in MEDIA_DIRECTORY.iterdir()
            if path.is_file()
            and path.suffix.lower() in IMAGE_EXTENSIONS | VIDEO_EXTENSIONS
            and MEDIA_FILENAME_PATTERN.fullmatch(path.name) is not None
        )
    except OSError as error:
        logger.exception("No se pudieron listar los fondos multimedia")
        raise HTTPException(
            status_code=500,
            detail="No se pudieron listar los fondos multimedia.",
        ) from error
    with SETTINGS_LOCK:
        current = _load_app_settings()["background"]["filename"]
    return {"files": files, "current": current}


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
    is_desktop = websocket.headers.get("x-pocketpc-client") == "desktop"
    loop = asyncio.get_running_loop()
    # Legacy clients never send a view and keep the original protocol.
    view = "legacy"
    listening = False
    metadata = {"available": False}
    next_update = next_audio = 0.0
    incoming = asyncio.create_task(websocket.receive())
    changed = asyncio.create_task(settings_queue.get())
    try:
        while True:
            now = loop.time()
            wants_media = view in {"legacy", "full", "media"}
            if now >= next_update and view != "idle":
                payload = {}
                if view in {"legacy", "full", "stats"}:
                    payload = await asyncio.to_thread(_collect_stats, None)
                if is_desktop:
                    payload["phones"] = SETTINGS_CONNECTIONS.phone_count()
                if wants_media:
                    metadata = await _read_media_metadata()
                    payload["media"] = metadata
                await websocket.send_json(payload)
                next_update = now + (5.0 if view == "presence" else 1.0)

            playing = wants_media and metadata.get("status") == "playing"
            if playing != listening:
                if playing:
                    LIVE_AUDIO.add_listener()
                else:
                    LIVE_AUDIO.remove_listener()
                listening = playing
            if playing and now >= next_audio:
                frame = {"type": "audio", "audio_bands": LIVE_AUDIO.bands()}
                if view == "legacy":
                    frame["media"] = metadata
                await websocket.send_json(frame)
                next_audio = now + MEDIA_FRAME_INTERVAL

            deadline = min(next_update, next_audio) if playing else next_update
            timeout = None if view == "idle" else max(0, deadline - loop.time())
            done, _ = await asyncio.wait(
                (incoming, changed), timeout=timeout, return_when=asyncio.FIRST_COMPLETED
            )
            if incoming in done:
                message = incoming.result()
                if message["type"] == "websocket.disconnect":
                    break
                incoming = asyncio.create_task(websocket.receive())
                raw = message.get("text") or ""
                if len(raw) <= 100:
                    try:
                        request = json.loads(raw)
                    except ValueError:
                        request = None
                    if isinstance(request, dict) and request.get("type") == "view":
                        target = request.get("view")
                        if target in ("idle", "presence", "stats", "media", "full") and target != view:
                            view = target
                            next_update = next_audio = 0.0
            if changed in done:
                event = dict(changed.result())
                changed = asyncio.create_task(settings_queue.get())
                if view in {"legacy", "stats", "full"}:
                    event.update(await asyncio.to_thread(_collect_stats, None))
                if is_desktop:
                    event["phones"] = SETTINGS_CONNECTIONS.phone_count()
                if view in {"legacy", "media", "full"}:
                    event["media"] = metadata
                await websocket.send_json(event)
    except WebSocketDisconnect:
        pass
    finally:
        incoming.cancel()
        changed.cancel()
        if listening:
            LIVE_AUDIO.remove_listener()
        SETTINGS_CONNECTIONS.unregister(client_id)
        # Finish both pending reads even if Starlette cancels the connection.
        with anyio.CancelScope(shield=True):
            await asyncio.gather(incoming, changed, return_exceptions=True)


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
            _launch_app_path(app_item["path"])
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


@app.get("/programs", dependencies=[Depends(require_token)])
def list_programs(request: Request):
    programs = _scan_programs()
    # Existing Flutter clients require type when decoding ProgramInfo.
    if request.headers.get("user-agent", "").startswith(("Dart/", "Mozilla/")) or (
        request.headers.get("x-pocketpc-client") == "mobile"
    ):
        for program in programs:
            program["type"] = _program_type(program["ext"])
    return programs


class ConsoleRequest(BaseModel):
    command: str = Field(min_length=1, max_length=8192)


_console_lock = threading.Lock()


def _desktop_peer(request: Request):
    # ADB reverse also connects via loopback. Verify the client end of this socket.
    peer = request.client
    server = request.scope.get("server")
    if not peer or not server or peer.host not in {"127.0.0.1", "::1"}:
        return False
    try:
        for conn in psutil.net_connections(kind="tcp"):
            if (conn.pid and conn.laddr == tuple(peer) and conn.raddr == tuple(server)
                    and conn.status == psutil.CONN_ESTABLISHED):
                return psutil.Process(conn.pid).name().lower() in {
                    "pocketpcadmin.exe", "electron.exe",
                }
    except (psutil.Error, OSError):
        pass
    return False


@app.post("/console/powershell", dependencies=[Depends(require_token)])
def run_console(payload: ConsoleRequest, request: Request):
    if not _desktop_peer(request):
        raise HTTPException(403, "Usa la consola de Pocket PC en este equipo.")
    if not payload.command.strip() or "\x00" in payload.command:
        raise HTTPException(422, "Comando no válido.")
    if not _console_lock.acquire(blocking=False):
        raise HTTPException(409, "Hay otro comando en curso.")
    try:
        result = subprocess.run(
            ["powershell", "-NoProfile", "-Command", payload.command],
            capture_output=True, text=True, timeout=15, errors="replace",
            stdin=subprocess.DEVNULL, creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
        )
        return {"stdout": result.stdout, "stderr": result.stderr, "exit_code": result.returncode}
    except subprocess.TimeoutExpired:
        raise HTTPException(504, "PowerShell superó el límite de 15 segundos.") from None
    except OSError:
        raise HTTPException(503, "No se pudo iniciar PowerShell.") from None
    finally:
        _console_lock.release()


@app.get("/browse", dependencies=[Depends(require_token)])
def browse_directory(path: str = ""):
    """Explora el sistema de archivos sin importar la extensión."""
    target = path.strip()
    if not target:
        return {"path": "", "parent": None, "entries": _browse_roots()}

    directory = Path(target).expanduser()
    if not directory.is_dir():
        raise HTTPException(status_code=400, detail="No se encontró la carpeta")

    try:
        children = sorted(
            directory.iterdir(),
            key=lambda child: (not child.is_dir(), child.name.casefold()),
        )
    except OSError as error:
        raise HTTPException(status_code=400, detail=str(error)) from error

    entries = []
    for child in children[:BROWSE_MAX_ENTRIES]:
        try:
            is_dir = child.is_dir()
        except OSError:
            continue
        suffix = child.suffix.lower()
        entries.append(
            {
                "name": child.name,
                "path": str(child),
                "is_dir": is_dir,
                "ext": suffix,
                "type": _entry_type(str(child), is_dir, suffix),
            }
        )

    parent = str(directory.parent) if directory.parent != directory else None
    return {"path": str(directory), "parent": parent, "entries": entries}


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
                else _resolve_launchable(request.path.strip())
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


# 3. CONTROL MULTIMEDIA (WINDOWS) Y MÚSICA EN VIVO
MEDIA_BAND_COUNT = 20
MEDIA_FFT_SIZE = 2048
MEDIA_SMOOTHING = 0.6
MEDIA_MIN_FREQ = 40.0
MEDIA_MAX_FREQ = 16000.0
# ~18 FPS con música sonando; 1 FPS en reposo (solo para actualizar el estado).
MEDIA_FRAME_INTERVAL = 1 / 18
_SMTC_MANAGER = None


def _timespan_ms(value) -> int:
    if value is None:
        return 0
    if isinstance(value, datetime.timedelta):
        return max(0, int(value.total_seconds() * 1000))
    try:
        return max(0, int(value / 10000))  # ticks de 100 ns
    except (TypeError, ValueError):
        return 0


def _media_source_label(app_id: str) -> str:
    lowered = (app_id or "").lower()
    if "spotify" in lowered:
        return "Spotify"
    if "msedge" in lowered or "edge" in lowered:
        return "Edge"
    if "chrome" in lowered:
        return "Chrome"
    if "firefox" in lowered:
        return "Firefox"
    if "youtube" in lowered:
        return "YouTube Music"
    if "vlc" in lowered:
        return "VLC"
    if "medi player" in lowered or "zune" in lowered or "groove" in lowered:
        return "Reproductor"
    if not app_id:
        return "Reproductor"
    return app_id.rsplit("\\", 1)[-1].rsplit(".", 1)[0] or "Reproductor"


async def _smtc_session():
    """Devuelve la sesión SMTC activa o None si Windows/smart library no está."""
    global _SMTC_MANAGER
    if _media_control is None:
        return None
    try:
        if _SMTC_MANAGER is None:
            _SMTC_MANAGER = await (
                _media_control
                .GlobalSystemMediaTransportControlsSessionManager.request_async()
            )
        return _SMTC_MANAGER.get_current_session()
    except Exception:  # noqa: BLE001 - SMTC no disponible nunca debe romper el agente
        _SMTC_MANAGER = None
        return None


async def _smtc_control(action: str) -> bool:
    session = await _smtc_session()
    if session is None:
        return False
    try:
        if action == "toggle":
            return bool(await session.try_toggle_play_pause_async())
        if action == "next":
            return bool(await session.try_skip_next_async())
        if action == "previous":
            return bool(await session.try_skip_previous_async())
    except Exception:  # noqa: BLE001
        return False
    return False


async def _media_thumbnail(props) -> str | None:
    """Carátula en Base64 (opcional y ligera); None si no se puede leer."""
    if _media_streams is None:
        return None
    try:
        reference = props.thumbnail
        if reference is None:
            return None
        stream = await reference.open_read_async()
        size = int(stream.size)
        if size <= 0 or size > 400_000:
            return None
        reader = _media_streams.DataReader(stream)
        if not await reader.load_async(size):
            return None
        raw = bytes(reader.read_buffer(size))
        return base64.b64encode(raw).decode("ascii")
    except Exception:  # noqa: BLE001
        return None


async def _read_media_metadata() -> dict:
    """Metadatos universales de la sesión multimedia activa (Spotify/YT/browser)."""
    session = await _smtc_session()
    if session is None:
        return {"available": False}
    try:
        props = await session.try_get_media_properties_async()
    except Exception:  # noqa: BLE001
        return {"available": False}
    if props is None:
        return {"available": False}

    try:
        status_value = int(session.get_playback_info().playback_status)
    except Exception:  # noqa: BLE001
        status_value = 0
    status = {4: "playing", 5: "paused", 3: "stopped"}.get(status_value, "unknown")

    position_ms = duration_ms = 0
    try:
        timeline = session.get_timeline_properties()
        position_ms = _timespan_ms(timeline.position)
        duration_ms = _timespan_ms(timeline.end_time)
    except Exception:  # noqa: BLE001
        pass

    try:
        app_id = session.source_app_user_model_id or ""
    except Exception:  # noqa: BLE001
        app_id = ""

    return {
        "available": True,
        "title": getattr(props, "title", "") or "",
        "artist": getattr(props, "artist", "") or "",
        "album": getattr(props, "album_title", "") or "",
        "source": _media_source_label(app_id),
        "sourceId": app_id,
        "status": status,
        "positionMs": position_ms,
        "durationMs": duration_ms,
        "thumbnail": await _media_thumbnail(props),
    }


class LiveAudioAnalyzer:
    """Captura loopback del audio del sistema y calcula bandas normalizadas.

    Corre en un hilo aparte y solo mientras haya clientes escuchando música. Si
    falta numpy o las librerías de captura, devuelve un arreglo de ceros.
    """

    def __init__(self):
        self._bands = [0.0] * MEDIA_BAND_COUNT
        self._lock = threading.Lock()
        self._thread: threading.Thread | None = None
        self._stop = threading.Event()
        self._listeners = 0
        self._listeners_lock = threading.Lock()
        self._edges = (
            _numpy.logspace(
                _numpy.log10(MEDIA_MIN_FREQ),
                _numpy.log10(MEDIA_MAX_FREQ),
                MEDIA_BAND_COUNT + 1,
            )
            if _numpy is not None
            else None
        )

    @property
    def available(self) -> bool:
        return _numpy is not None and (_pyaudio is not None or _soundcard is not None)

    def add_listener(self) -> None:
        with self._listeners_lock:
            self._listeners += 1
            if self._listeners == 1:
                self._start()

    def remove_listener(self) -> None:
        with self._listeners_lock:
            self._listeners = max(0, self._listeners - 1)
            if self._listeners == 0:
                self._stop_capture()

    def bands(self) -> list[float]:
        with self._lock:
            return list(self._bands)

    def _start(self) -> None:
        if not self.available or (self._thread and self._thread.is_alive()):
            return
        self._stop.clear()
        self._thread = threading.Thread(
            target=self._run, name="pocket-pc-audio", daemon=True
        )
        self._thread.start()

    def _stop_capture(self) -> None:
        self._stop.set()
        thread, self._thread = self._thread, None
        if thread is not None:
            thread.join(timeout=2)
        with self._lock:
            self._bands = [0.0] * MEDIA_BAND_COUNT

    def _run(self) -> None:
        try:
            if _pyaudio is not None:
                self._run_pyaudio()
            elif _soundcard is not None:
                self._run_soundcard()
        except Exception as error:  # noqa: BLE001 - nunca debe tumbar el agente
            logger.info("Captura de audio detenida: %s", error)

    def _wasapi_loopback(self, audio):
        wasapi = audio.get_host_api_info_by_type(_pyaudio.paWASAPI)
        device = audio.get_device_info_by_index(wasapi["defaultOutputDevice"])
        if not device.get("isLoopbackDevice"):
            for loopback in audio.get_loopback_device_info_generator():
                if device["name"] in loopback["name"]:
                    device = loopback
                    break
        rate = int(device["defaultSampleRate"])
        channels = max(1, int(device.get("maxInputChannels", 2)))
        return rate, channels, device["index"]

    def _run_pyaudio(self) -> None:
        audio = _pyaudio.PyAudio()
        stream = None
        try:
            rate, channels, index = self._wasapi_loopback(audio)
            stream = audio.open(
                format=_pyaudio.paInt16,
                channels=channels,
                rate=rate,
                input=True,
                input_device_index=index,
                frames_per_buffer=MEDIA_FFT_SIZE,
            )
        except Exception as error:  # noqa: BLE001
            logger.info("Captura de audio no disponible (WASAPI): %s", error)
            audio.terminate()
            return
        try:
            while not self._stop.is_set():
                try:
                    raw = stream.read(MEDIA_FFT_SIZE, exception_on_overflow=False)
                except Exception:  # noqa: BLE001
                    break
                samples = _numpy.frombuffer(raw, dtype=_numpy.int16).astype(
                    _numpy.float32
                )
                if channels > 1:
                    samples = samples.reshape(-1, channels).mean(axis=1)
                self._publish(samples, rate)
        finally:
            try:
                stream.stop_stream()
                stream.close()
            except Exception:  # noqa: BLE001
                pass
            audio.terminate()

    def _run_soundcard(self) -> None:
        try:
            speaker = _soundcard.default_speaker()
            microphone = _soundcard.get_microphone(
                id=str(speaker.id), include_loopback=True
            )
        except Exception as error:  # noqa: BLE001
            logger.info("Captura de audio no disponible (soundcard): %s", error)
            return
        try:
            with microphone.recorder(
                samplerate=48000, channels=2, blocksize=MEDIA_FFT_SIZE
            ) as recorder:
                while not self._stop.is_set():
                    data = recorder.record(numframes=MEDIA_FFT_SIZE)
                    samples = _numpy.asarray(data, dtype=_numpy.float32) * 32768.0
                    if samples.ndim > 1:
                        samples = samples.mean(axis=1)
                    self._publish(samples, 48000)
        except Exception as error:  # noqa: BLE001
            logger.info("Captura de audio interrumpida (soundcard): %s", error)

    def _publish(self, mono, rate: int) -> None:
        if _numpy is None or self._edges is None or mono.size < 16 or rate <= 0:
            return
        try:
            windowed = mono * _numpy.hanning(mono.size)
            spectrum = _numpy.abs(_numpy.fft.rfft(windowed)) / (mono.size / 2.0)
            freqs = _numpy.fft.rfftfreq(mono.size, 1.0 / rate)
            levels = []
            for index in range(MEDIA_BAND_COUNT):
                mask = (freqs >= self._edges[index]) & (
                    freqs < self._edges[index + 1]
                )
                levels.append(float(_numpy.mean(spectrum[mask])) if mask.any() else 0.0)
            normalized = _numpy.asarray(levels) / 32768.0
            decibels = 20.0 * _numpy.log10(normalized + 1e-7)
            target = _numpy.clip((decibels + 70.0) / 60.0, 0.0, 1.0)
            with self._lock:
                self._bands = [
                    round(
                        MEDIA_SMOOTHING * self._bands[i]
                        + (1 - MEDIA_SMOOTHING) * float(target[i]),
                        4,
                    )
                    for i in range(MEDIA_BAND_COUNT)
                ]
        except Exception:  # noqa: BLE001
            return


LIVE_AUDIO = LiveAudioAnalyzer()


@app.get("/media/now", dependencies=[Depends(require_token)])
async def media_now():
    """Estado puntual del reproductor activo (respaldo de sondeo)."""
    return {
        "media": await _read_media_metadata(),
        "audio_bands": LIVE_AUDIO.bands(),
    }


@app.post("/action/media", dependencies=[Depends(require_token)])
async def media_control(request: MediaRequest):
    smtc_actions = {
        "play_pause": "toggle",
        "next_track": "next",
        "prev_track": "previous",
    }
    if request.action in smtc_actions:
        if await _smtc_control(smtc_actions[request.action]):
            return {"mensaje": f"Acción ejecutada: {request.action}"}

    # Códigos de teclas multimedia de Windows (respaldo para volumen, etc.)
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


_MOBILE_PAGES = {"dashboard", "launcher", "media", "energy", "settings",
                 "steam", "obs", "discord", "console", "voice"}


def _desktop_pages():
    try:
        config = json.loads(CONFIG_PATH.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
    pages = config.get("pages") if isinstance(config, dict) else None
    if isinstance(pages, list) and pages and all(
        isinstance(page, str) and page in _MOBILE_PAGES for page in pages
    ):
        return list(dict.fromkeys(pages))
    return None


@app.get("/mobile/layout", dependencies=[Depends(require_token)])
def mobile_layout():
    try:
        version = str(APPS_PATH.stat().st_mtime_ns)
    except OSError:
        version = None
    return {"pages": _desktop_pages(), "apps_version": version}


def _require_mobile_voice():
    if "voice" not in (_desktop_pages() or []):
        raise HTTPException(403, "Activa Voz en Páginas desde el PC.")


@app.post("/mobile/transcribe", dependencies=[Depends(require_token), Depends(_require_mobile_voice)])
def mobile_transcribe(file: UploadFile = File(...)):
    return cactus_ai.transcribe(file, speech_command=True)


@app.post("/mobile/command", dependencies=[Depends(require_token), Depends(_require_mobile_voice)])
async def mobile_command(command: voice.VoiceCommand):
    phrase = voice.normalize(command.transcript)
    for action, pattern, label in (
        ("shutdown", r"apaga[r]?(?: (?:el )?(?:pc|equipo|computador))?", "Apagar el PC"),
        ("restart", r"reinicia[r]?(?: (?:el )?(?:pc|equipo|computador))?", "Reiniciar el PC"),
        ("logout", r"(?:cerrar|cierra) (?:la )?sesion", "Cerrar sesión"),
    ):
        if re.fullmatch(pattern, phrase):
            return {"requires_confirmation": True, "action": action, "message": label}
    return await voice_command(command)


@app.post("/ai/command", dependencies=[Depends(require_token), Depends(cactus_ai.local_only)])
async def voice_command(command: voice.VoiceCommand):
    async def media(action):
        return await media_control(MediaRequest(action=action))

    return await voice.execute(command, _read_apps, _launch_app_path, media)


@app.post("/action/power", dependencies=[Depends(require_token)])
def power_control(request: PowerRequest):
    def schedule(flag: str, delay: int) -> None:
        subprocess.Popen(["shutdown", flag, "/t", str(delay)])

    def screen_off() -> None:
        hwnd_broadcast = 0xFFFF
        wm_syscommand = 0x0112
        sc_monitorpower = 0xF170
        ctypes.windll.user32.SendMessageW(
            hwnd_broadcast, wm_syscommand, sc_monitorpower, 2
        )

    delay = request.seconds if request.seconds is not None else 30
    actions = {
        "lock": lambda: ctypes.windll.user32.LockWorkStation(),
        "sleep": lambda: ctypes.windll.powrprof.SetSuspendState(0, 0, 0),
        "hibernate": lambda: subprocess.Popen(["shutdown", "/h"]),
        "logout": lambda: subprocess.Popen(["shutdown", "/l"]),
        "screen_off": screen_off,
        "shutdown": lambda: schedule("/s", delay),
        "restart": lambda: schedule("/r", delay),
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


# 4. CONSOLA E INTEGRACIONES LOCALES
class ObsActionRequest(BaseModel):
    action: Literal[
        "start_stream",
        "stop_stream",
        "toggle_stream",
        "start_record",
        "stop_record",
        "toggle_record",
        "toggle_mute",
        "set_scene",
    ]
    value: str | None = None


class SteamLaunchRequest(BaseModel):
    appid: str = Field(min_length=1, max_length=20)


class OpenLinkRequest(BaseModel):
    target: Literal["discord", "steam"]


def _running_process_names() -> set[str]:
    names: set[str] = set()
    for process in psutil.process_iter(["name"]):
        name = process.info.get("name")
        if name:
            names.add(name.casefold())
    return names


def _open_target(target: str, label: str = "destino") -> dict:
    if os.name != "nt":
        raise HTTPException(
            status_code=501,
            detail="Abrir aplicaciones solo está disponible en Windows.",
        )
    startfile = getattr(os, "startfile", None)
    if startfile is None:
        raise HTTPException(
            status_code=501,
            detail="El Explorador de Windows no está disponible.",
        )
    try:
        startfile(target)
    except OSError as error:
        logger.exception("No se pudo abrir %s", label)
        raise HTTPException(
            status_code=500,
            detail=f"No se pudo abrir {label}.",
        ) from error
    return {"message": f"Abriendo {label}…"}


@app.get("/system/logs", dependencies=[Depends(require_token)])
def get_system_logs():
    return {"items": LOG_BUFFER.snapshot()[-100:]}


@app.post("/system/restart", dependencies=[Depends(require_token)])
def restart_agent():
    def relaunch():
        time.sleep(0.6)
        if getattr(sys, "frozen", False):
            command = [sys.executable, *sys.argv[1:]]
        else:
            command = [sys.executable, *sys.argv]
        subprocess.Popen(command, close_fds=True)
        os._exit(0)

    threading.Thread(target=relaunch, name="pocket-pc-restart", daemon=True).start()
    return {"message": "Reiniciando el agente…"}


@app.post("/system/reset-settings", dependencies=[Depends(require_token)])
def reset_app_settings():
    settings_data = _settings_dict(
        AppSettings(pages=["dashboard", "launcher", "media", "energy", "settings"])
    )
    _save_app_settings(settings_data)
    SETTINGS_CONNECTIONS.broadcast(settings_data)
    return settings_data


# --- Discord (RPC por IPC local) ---
_DISCORD_IPC_INDEXES = range(4)


def _discord_rpc_send(handle, opcode: int, payload: dict) -> None:
    body = json.dumps(payload).encode("utf-8")
    handle.write(struct.pack("<ii", opcode, len(body)) + body)


def _discord_rpc_receive(handle) -> tuple[int, dict]:
    header = handle.read(8)
    if len(header) < 8:
        raise ValueError("Respuesta incompleta de Discord")
    opcode, length = struct.unpack("<ii", header)
    body = handle.read(length)
    if len(body) < length:
        raise ValueError("Respuesta incompleta de Discord")
    return opcode, json.loads(body.decode("utf-8"))


def _discord_rpc_user(client_id: str):
    """Lee el usuario conectado a Discord mediante el IPC local (Windows)."""
    if os.name != "nt" or not client_id.isdigit():
        return None
    for index in _DISCORD_IPC_INDEXES:
        try:
            handle = open(rf"\\.\pipe\discord-ipc-{index}", "r+b", buffering=0)
        except OSError:
            continue
        try:
            _discord_rpc_send(handle, 0, {"v": 1, "client_id": client_id})
            deadline = time.time() + 2
            while time.time() < deadline:
                opcode, payload = _discord_rpc_receive(handle)
                if opcode == 1 and payload.get("evt") == "READY":
                    return payload.get("data", {}).get("user") or {}
                if opcode in (3, 4):
                    return None
        except (OSError, ValueError, KeyError):
            continue
        finally:
            try:
                handle.close()
            except OSError:
                pass
    return None


@app.get("/integrations/discord", dependencies=[Depends(require_token)])
def get_discord_status():
    running = "discord.exe" in _running_process_names()
    client_id = _load_app_settings()["integrations"]["discordClientId"].strip()
    user = None
    if running and client_id:
        try:
            user = _discord_rpc_user(client_id)
        except (OSError, ValueError):
            user = None
    result = {
        "running": running,
        "client_configured": bool(client_id),
        "user": None,
    }
    if user:
        avatar = user.get("avatar")
        user_id = user.get("id")
        result["user"] = {
            "id": user_id,
            "name": user.get("global_name") or user.get("username"),
            "handle": user.get("username"),
            "avatar_url": (
                f"https://cdn.discordapp.com/avatars/{user_id}/{avatar}.png?size=128"
                if avatar and user_id
                else None
            ),
        }
    return result


# --- Steam (juegos instalados y ofertas) ---
_STEAM_APP_MANIFEST = re.compile(r"appmanifest_(\d+)\.acf$", re.IGNORECASE)


def _steam_install_path():
    if os.name != "nt":
        return None
    try:
        import winreg
    except ImportError:
        return None
    locations = (
        (winreg.HKEY_CURRENT_USER, r"Software\Valve\Steam", "SteamPath"),
        (winreg.HKEY_LOCAL_MACHINE, r"SOFTWARE\WOW6432Node\Valve\Steam", "InstallPath"),
        (winreg.HKEY_LOCAL_MACHINE, r"SOFTWARE\Valve\Steam", "InstallPath"),
    )
    for root, key_path, value_name in locations:
        try:
            with winreg.OpenKey(root, key_path) as key:
                value, _ = winreg.QueryValueEx(key, value_name)
        except OSError:
            continue
        if value and Path(value).is_dir():
            return Path(value)
    return None


def _steam_library_paths() -> list[Path]:
    install = _steam_install_path()
    if install is None:
        return []
    libraries = [install]
    vdf = install / "steamapps" / "libraryfolders.vdf"
    try:
        text = vdf.read_text(encoding="utf-8", errors="ignore")
    except OSError:
        return libraries
    for match in re.finditer(r'"path"\s*"([^"]+)"', text):
        candidate = Path(match.group(1).replace("\\\\", "\\"))
        if candidate.is_dir() and candidate not in libraries:
            libraries.append(candidate)
    return libraries


def _steam_installed_games() -> list[dict]:
    libraries = list(_steam_library_paths())
    rows = _native_index(("steam", library / "steamapps") for library in libraries)
    if rows is None:
        return _python_steam_games(libraries)
    games = [{"appid": app_id, "name": name} for _, app_id, name in rows]
    return sorted(games, key=lambda game: game["name"].casefold())


def _python_steam_games(libraries) -> list[dict]:
    games: list[dict] = []
    seen: set[str] = set()
    for library in libraries:
        steamapps = library / "steamapps"
        if not steamapps.is_dir():
            continue
        for manifest in steamapps.glob("appmanifest_*.acf"):
            match = _STEAM_APP_MANIFEST.search(manifest.name)
            if match is None:
                continue
            try:
                text = manifest.read_text(encoding="utf-8", errors="ignore")
            except OSError:
                continue
            id_match = re.search(r'"appid"\s*"([1-9][0-9]*)"', text, re.I)
            app_id = (id_match or match).group(1)
            if app_id in seen:
                continue
            name_match = re.search(r'"name"\s*"([^"]+)"', text, re.I)
            if name_match is None:
                continue
            seen.add(app_id)
            games.append({"appid": app_id, "name": name_match.group(1)})
    return sorted(games, key=lambda game: game["name"].casefold())


@app.get("/integrations/steam", dependencies=[Depends(require_token)])
def get_steam_status():
    install = _steam_install_path()
    try:
        games = _steam_installed_games()
    except OSError:
        logger.exception("No se pudieron leer los juegos instalados de Steam")
        games = []
    return {
        "running": "steam.exe" in _running_process_names(),
        "install_path": str(install) if install is not None else None,
        "games": games,
        "games_count": len(games),
    }


def _steam_store_json(path: str, params: dict) -> dict:
    url = "https://store.steampowered.com" + path
    if params:
        url = url + "?" + urllib.parse.urlencode(params)
    request_object = urllib.request.Request(url, headers={"User-Agent": "PocketPC/1.0"})
    with urllib.request.urlopen(request_object, timeout=6) as response:
        return json.loads(response.read().decode("utf-8"))


def _steam_api_json(path: str, params: dict) -> dict:
    url = "https://api.steampowered.com" + path + "?" + urllib.parse.urlencode(params)
    request_object = urllib.request.Request(url, headers={"User-Agent": "PocketPC/1.0"})
    with urllib.request.urlopen(request_object, timeout=6) as response:
        return json.loads(response.read().decode("utf-8"))


@app.get("/integrations/steam/deals", dependencies=[Depends(require_token)])
def get_steam_deals():
    try:
        payload = _steam_store_json(
            "/api/featuredcategories",
            {"cc": "us", "l": "spanish"},
        )
        items = payload.get("specials", {}).get("items", []) or []
        deals = [
            {
                "id": item.get("id"),
                "name": item.get("name"),
                "discount": item.get("discount_percent"),
                "final": item.get("final_price"),
                "original": item.get("original_price"),
                "currency": item.get("currency"),
            }
            for item in items[:8]
            if isinstance(item, dict) and item.get("name")
        ]
    except (OSError, ValueError, urllib.error.URLError) as error:
        logger.exception("No se pudieron obtener las ofertas de Steam")
        raise HTTPException(
            status_code=503,
            detail="No se pudieron obtener las ofertas de Steam. Revisa tu conexión a Internet.",
        ) from error
    return {"items": deals}


@app.get("/integrations/steam/friends", dependencies=[Depends(require_token)])
def get_steam_friends():
    integrations = _load_app_settings()["integrations"]
    api_key = integrations["steamApiKey"].strip()
    steam_id = integrations["steamId"].strip()
    if not api_key or not steam_id:
        return {"configured": False, "friends": []}
    try:
        friends_payload = _steam_api_json(
            "/ISteamUser/GetFriendList/v1/",
            {"key": api_key, "steamid": steam_id, "relationship": "friend"},
        )
        identifiers = [
            friend.get("steamid")
            for friend in friends_payload.get("friendslist", {}).get("friends", [])
            if isinstance(friend, dict)
        ]
        identifiers = [identifier for identifier in identifiers if identifier][:40]
        summaries: dict[str, dict] = {}
        if identifiers:
            summaries_payload = _steam_api_json(
                "/ISteamUser/GetPlayerSummaries/v2/",
                {"key": api_key, "steamids": ",".join(identifiers)},
            )
            for player in summaries_payload.get("response", {}).get("players", []):
                if isinstance(player, dict):
                    summaries[player.get("steamid")] = player
        friends = []
        for identifier in identifiers:
            player = summaries.get(identifier, {})
            friends.append(
                {
                    "id": identifier,
                    "name": player.get("personaname"),
                    "avatar": player.get("avatarfull"),
                    "online": bool(player.get("personastate", 0)),
                    "game": player.get("gameextrainfo"),
                }
            )
        friends.sort(key=lambda friend: (not friend["online"], friend["name"] or ""))
        return {"configured": True, "friends": friends}
    except (OSError, ValueError, urllib.error.URLError) as error:
        logger.exception("No se pudieron obtener los amigos de Steam")
        raise HTTPException(
            status_code=503,
            detail="No se pudieron obtener los amigos de Steam. Verifica la API Key.",
        ) from error


@app.post("/action/steam/launch", dependencies=[Depends(require_token)])
def launch_steam_game(request: SteamLaunchRequest):
    app_id = request.appid.strip()
    if not app_id.isdigit():
        raise HTTPException(status_code=400, detail="Identificador de juego no válido.")
    return _open_target(f"steam://rungameid/{app_id}", f"el juego {app_id}")


@app.post("/action/open-link", dependencies=[Depends(require_token)])
def open_known_link(request: OpenLinkRequest):
    targets = {
        "discord": ("discord://", "Discord"),
        "steam": ("steam://open/main", "Steam"),
    }
    target, label = targets[request.target]
    return _open_target(target, label)


# --- OBS Studio (obs-websocket 5.x) ---
OBS_CLIENT_ACTIONS = {
    "start_stream": "StartStream",
    "stop_stream": "StopStream",
    "toggle_stream": "ToggleStream",
    "start_record": "StartRecord",
    "stop_record": "StopRecord",
    "toggle_record": "ToggleRecord",
}


def _obs_auth_string(password: str, authentication: dict) -> str:
    secret = base64.b64encode(
        hashlib.sha256(
            (password + authentication.get("salt", "")).encode("utf-8")
        ).digest()
    ).decode("ascii")
    return base64.b64encode(
        hashlib.sha256(
            (secret + authentication.get("challenge", "")).encode("utf-8")
        ).digest()
    ).decode("ascii")


async def _obs_session(port: int, password: str, commands: list[tuple]) -> list[dict]:
    """Ejecuta varias peticiones sobre una sola conexión con obs-websocket."""
    try:
        import websockets
    except ImportError as error:
        raise HTTPException(
            status_code=503,
            detail="Este agente no incluye el cliente de obs-websocket.",
        ) from error
    if not isinstance(port, int) or not 1 <= port <= 65535:
        raise HTTPException(
            status_code=400,
            detail="El puerto de OBS debe estar entre 1 y 65535.",
        )
    try:
        async with websockets.connect(
            f"ws://127.0.0.1:{port}",
            open_timeout=4,
            close_timeout=2,
            max_size=None,
        ) as websocket:
            hello = json.loads(await asyncio.wait_for(websocket.recv(), timeout=4))
            if hello.get("op") != 0:
                raise HTTPException(
                    status_code=502,
                    detail="obs-websocket devolvió un saludo inesperado.",
                )
            hello_data = hello.get("d", {})
            identify = {"rpcVersion": hello_data.get("rpcVersion", 1)}
            authentication = hello_data.get("authentication")
            if authentication:
                if not password:
                    raise HTTPException(
                        status_code=401,
                        detail="OBS requiere la contraseña de WebSocket.",
                    )
                identify["authentication"] = _obs_auth_string(password, authentication)
            await websocket.send(json.dumps({"op": 1, "d": identify}))
            identified = json.loads(await asyncio.wait_for(websocket.recv(), timeout=4))
            if identified.get("op") != 2:
                raise HTTPException(
                    status_code=401,
                    detail="No se pudo autenticar con obs-websocket. Revisa la contraseña.",
                )

            results = []
            for request_type, request_data in commands:
                request_id = uuid.uuid4().hex
                request_message = {
                    "op": 6,
                    "d": {"requestType": request_type, "requestId": request_id},
                }
                if request_data is not None:
                    request_message["d"]["requestData"] = request_data
                await websocket.send(json.dumps(request_message))
                while True:
                    message = json.loads(
                        await asyncio.wait_for(websocket.recv(), timeout=5)
                    )
                    data = message.get("d", {})
                    if message.get("op") == 7 and data.get("requestId") == request_id:
                        status = data.get("requestStatus", {})
                        if not status.get("result"):
                            raise HTTPException(
                                status_code=502,
                                detail=status.get("comment")
                                or "OBS rechazó la petición.",
                            )
                        results.append(data.get("responseData") or {})
                        break
            return results
    except HTTPException:
        raise
    except Exception as error:  # noqa: BLE001 - errores variados de red/websocket
        logger.warning("No se pudo contactar a obs-websocket: %s", error)
        raise HTTPException(
            status_code=503,
            detail=(
                "No se pudo conectar con OBS. Abre OBS 28 o superior con el "
                "servidor WebSocket (Herramientas > WebSocket) activado."
            ),
        ) from error


def _obs_connection_settings() -> tuple[int, str]:
    integrations = _load_app_settings()["integrations"]
    return integrations["obsPort"], integrations["obsPassword"]


@app.get("/integrations/obs", dependencies=[Depends(require_token)])
async def get_obs_status():
    port, password = _obs_connection_settings()
    try:
        stream, record, scenes = await _obs_session(
            port,
            password,
            [
                ("GetStreamStatus", None),
                ("GetRecordStatus", None),
                ("GetSceneList", None),
            ],
        )
    except HTTPException as error:
        return {"connected": False, "detail": error.detail}
    scene_list = [
        item.get("sceneName")
        for item in (scenes.get("scenes") or [])
        if isinstance(item, dict) and item.get("sceneName")
    ]
    return {
        "connected": True,
        "streaming": bool(stream.get("outputActive")),
        "recording": bool(record.get("outputActive")),
        "scene": scenes.get("currentProgramSceneName"),
        "scenes": scene_list,
    }


@app.post("/integrations/obs/action", dependencies=[Depends(require_token)])
async def run_obs_action(request: ObsActionRequest):
    port, password = _obs_connection_settings()
    if request.action == "set_scene":
        if not request.value:
            raise HTTPException(status_code=400, detail="Falta la escena a activar.")
        await _obs_session(
            port,
            password,
            [("SetCurrentProgramScene", {"sceneName": request.value})],
        )
        return {"message": f"Escena activada: {request.value}"}
    if request.action == "toggle_mute":
        (inputs,) = await _obs_session(
            port,
            password,
            [("GetInputList", {"inputKind": "wasapi_input_capture"})],
        )
        candidates = [
            item.get("inputName")
            for item in (inputs.get("inputs") or [])
            if isinstance(item, dict) and item.get("inputName")
        ]
        if not candidates:
            raise HTTPException(
                status_code=404,
                detail="No se encontró un micrófono en OBS.",
            )
        input_name = request.value or candidates[0]
        (state,) = await _obs_session(
            port,
            password,
            [("GetInputMute", {"inputName": input_name})],
        )
        muted = not bool(state.get("inputMuted"))
        await _obs_session(
            port,
            password,
            [("SetInputMute", {"inputName": input_name, "inputMuted": muted})],
        )
        return {
            "message": "Micrófono silenciado" if muted else "Micrófono activado",
            "muted": muted,
        }
    request_type = OBS_CLIENT_ACTIONS.get(request.action)
    if request_type is None:
        raise HTTPException(status_code=400, detail="Acción de OBS no válida.")
    await _obs_session(port, password, [(request_type, None)])
    return {"message": "Acción enviada a OBS."}


def _resource_directory():
    meipass = getattr(sys, "_MEIPASS", None)
    if meipass:
        return Path(meipass)
    return Path(__file__).resolve().parent


def _create_tray_image():
    for candidate in (
        _resource_directory() / "logo.png",
        Path(__file__).resolve().parent / "logo.png",
        Path(__file__).resolve().parent.parent / "assets" / "logo.png",
    ):
        if candidate.is_file():
            try:
                with Image.open(candidate) as logo:
                    return logo.convert("RGBA").resize((64, 64), Image.Resampling.LANCZOS)
            except OSError:
                continue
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
            proxy_headers=False,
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
