"""Spanish commands for the local push-to-talk interface."""
import re
from pathlib import Path

import psutil
from fastapi import HTTPException
from pydantic import BaseModel, Field, StrictBool


class VoiceCommand(BaseModel):
    transcript: str = Field(min_length=1, max_length=500)
    media: StrictBool = False
    launcher: StrictBool = False
    system: StrictBool = False


def normalize(text):
    text = text.lower().translate(str.maketrans("áéíóúü", "aeiouu"))
    return " ".join(text.strip(" ¿¡!?.").split())


def volume(action, target=None):
    try:
        from pycaw.pycaw import AudioUtilities
        endpoint = AudioUtilities.GetSpeakers().EndpointVolume
        if action in ("mute", "unmute"):
            endpoint.SetMute(int(action == "mute"), None)
        elif action != "query":
            if target is None:
                current = round(endpoint.GetMasterVolumeLevelScalar() * 100)
                target = max(0, min(100, current + (5 if action == "up" else -5)))
            endpoint.SetMasterVolumeLevelScalar(target / 100, None)
        level = round(endpoint.GetMasterVolumeLevelScalar() * 100)
        return f"Volumen al {level} %" + (" · Silenciado" if endpoint.GetMute() else "")
    except Exception as exc:
        raise HTTPException(503, "No se pudo acceder al dispositivo de sonido de Windows.") from exc


def require(allowed):
    if not allowed:
        raise HTTPException(403, "Activa el permiso correspondiente en Acciones permitidas.")


def open_registered(name, apps, launch):
    aliases = {"bloc de notas": "bloc de notas", "block de notas": "bloc de notas",
               "notepad": "bloc de notas", "calc": "calculadora", "google chrome": "chrome",
               "obs studio": "obs"}
    def key(value):
        value = normalize(value)
        return aliases.get(value, value)
    matches = [item for item in apps() if item.get("type", "app") == "app"
               and Path(item["path"]).suffix.lower() == ".exe"
               and key(item["name"]) == key(name)]
    if len(matches) != 1:
        raise HTTPException(422, "Necesito una única aplicación .exe con ese nombre en tus accesos directos.")
    item = matches[0]
    try:
        launch(item["path"])
    except OSError as exc:
        raise HTTPException(503, "Windows no pudo abrir la aplicación. Revisa el acceso directo.") from exc
    return {"tool": "launcher.open", "message": "Abriendo " + item["name"]}


LEVELS = {"cero": 0, "diez": 10, "veinte": 20, "treinta": 30, "cuarenta": 40,
          "cincuenta": 50, "sesenta": 60, "setenta": 70, "ochenta": 80,
          "noventa": 90, "cien": 100}


async def execute(command, apps, launch, media):
    text = normalize(command.transcript)
    text = re.sub(r"^(?:pocket[, ]+)?(?:por favor[, ]+)?", "", text)
    text = re.sub(r",? por favor$", "", text)
    app = re.fullmatch(r"(?:abre|abrir|inicia|lanza) (?:la |el )?(.+)", text)
    if app:
        require(command.launcher)
        return open_registered(app[1], apps, launch)

    patterns = {
        "up": r"(?:(?:sube|subir|aumenta)(?: el)? volumen|mas volumen|volumen arriba)",
        "down": r"(?:(?:baja|bajar|reduce)(?: el)? volumen|menos volumen|volumen abajo)",
        "mute": r"(?:silencia|silenciar|quita)(?: el)? (?:sonido|volumen|audio|pc)|silencio|silencia",
        "unmute": r"(?:activa|restaura|reactiva)(?: el)? (?:sonido|audio)|quita el silencio",
        "query": r"(?:cuanto volumen tengo|como esta el volumen|nivel de volumen)",
    }
    for action, pattern in patterns.items():
        if re.fullmatch(pattern, text):
            require(command.media)
            return {"tool": "volume." + action, "message": volume(action)}
    level = re.fullmatch(r"(?:(?:pon|poner|ajusta|sube|baja)(?: el)? )?volumen (?:al? |en )?([0-9]{1,3}|[a-z]+)(?: ?%| por ciento)?", text)
    if level:
        require(command.media)
        target = int(level[1]) if level[1].isdigit() else LEVELS.get(level[1])
        if target is None or target > 100:
            raise HTTPException(422, "Indica el volumen entre 0 y 100.")
        return {"tool": "volume.set", "message": volume("set", target)}

    for action, pattern, label in (
        ("next_track", r"(?:siguiente (?:cancion|pista)|pasa a la siguiente cancion|cambia de cancion)", "Siguiente pista"),
        ("prev_track", r"(?:anterior (?:cancion|pista)|(?:cancion|pista) anterior)", "Pista anterior"),
        ("play_pause", r"(?:pausa|reanuda|reproduce|continua|pausar)(?: la musica| el video| la reproduccion)?|play pausa", "Reproducir / pausar"),
    ):
        if re.fullmatch(pattern, text):
            require(command.media)
            await media(action)
            return {"tool": "media." + action, "message": "Tecla multimedia enviada · " + label}
    for metric, pattern in (
        ("RAM", r"(?:cuanta (?:memoria )?ram (?:estoy usando|uso)|uso de ram|memoria ram)"),
        ("CPU", r"(?:cuant[oa] cpu (?:estoy usando|uso)|uso de (?:la )?cpu|uso del procesador)"),
    ):
        if re.fullmatch(pattern, text):
            require(command.system)
            usage = psutil.virtual_memory().percent if metric == "RAM" else psutil.cpu_percent(interval=0.1)
            return {"tool": "system." + metric.lower(), "message": f"Uso de {metric} · {usage} %"}
    raise HTTPException(422, "No reconocí una orden compatible. Prueba con «sube el volumen».")
