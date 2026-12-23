"""Local-only Cactus tools. No filesystem paths are accepted from clients."""
import io
import logging
import os
import tempfile
import threading
import wave
from pathlib import Path

from fastapi import APIRouter, File, HTTPException, Request, UploadFile
from PIL import Image
from pydantic import BaseModel, Field

router = APIRouter(prefix="/ai")
_lock = threading.Lock()
LIMIT = 12 * 1024 * 1024


class Query(BaseModel):
    prompt: str = Field(min_length=1, max_length=500, pattern=r"\S")


def local_only(request: Request):
    if not request.client or request.client.host not in {"127.0.0.1", "::1"}:
        raise HTTPException(403, "Cactus solo está disponible en el PC local.")


def _run(job):
    if not _lock.acquire(blocking=False):
        raise HTTPException(409, "Cactus está procesando otra solicitud.")
    try:
        os.environ["CACTUS_TELEMETRY"] = "0"
        os.environ["HF_HUB_DISABLE_TELEMETRY"] = "1"
        os.environ.setdefault("HF_HUB_DOWNLOAD_TIMEOUT", "90")
        import cactus
        cactus.set_threads(max(1, min(4, (os.cpu_count() or 2) // 2)))
        return job(cactus)
    except HTTPException:
        raise
    except Exception as exc:
        logging.getLogger(__name__).warning("Cactus: %s", type(exc).__name__)
        raise HTTPException(503, "No se pudo ejecutar Cactus. Comprueba la conexión para descargar el modelo y la compatibilidad del motor con este PC.") from exc
    finally:
        _lock.release()


def _weather(cactus, prompt):
    @cactus.tool
    def get_weather(city: str):
        """Get the current weather for a city."""
        return {"city": city, "temp_c": 27, "sky": "clear"}

    with cactus.Cactus(tools=[get_weather]) as agent:
        return {"results": agent.run(prompt)["results"], "demo": True}


@router.post("/weather")
def weather(query: Query):
    return _run(lambda cactus: _weather(cactus, query.prompt))


def _media(file, audio, speech_command=False):
    data = file.file.read(LIMIT + 1)
    if len(data) > LIMIT:
        raise HTTPException(413, "El archivo supera los 12 MB.")
    with tempfile.TemporaryDirectory(prefix="pocketpc-ai-") as temp:
        path = Path(temp) / ("clip.wav" if audio else "photo.png")
        try:
            if audio:
                with wave.open(io.BytesIO(data), "rb") as wav:
                    if (wav.getframerate(), wav.getnchannels(), wav.getsampwidth()) != (16000, 1, 2):
                        raise ValueError()
                    frames = wav.getnframes()
                    if not 0 < frames <= 16000 * 180 or len(wav.readframes(frames)) != frames * 2:
                        raise ValueError()
                path.write_bytes(data)
            else:
                with Image.open(io.BytesIO(data), formats=["PNG", "JPEG"]) as image:
                    if image.width * image.height > 16000000:
                        raise ValueError()
                    image.thumbnail((1600, 1600))
                    image.convert("RGB").save(path)
        except (OSError, ValueError, EOFError, wave.Error, Image.DecompressionBombError) as exc:
            raise HTTPException(422, "Usa WAV mono PCM16 a 16 kHz (máximo 3 minutos) o PNG/JPEG de hasta 16 megapíxeles.") from exc
        if audio:
            options = {}
            if speech_command:
                options = {"language": "es", "keywords": [
                    "volumen", "sube", "baja", "ram", "cpu", "calculadora",
                    "sonido", "abre", "musica",
                ]}
            return _run(lambda cactus: {"text": cactus.transcribe(str(path), **options)["text"]})
        return _run(lambda cactus: {"description": cactus.Mirage().describe(str(path))})


@router.post("/transcribe")
def transcribe(file: UploadFile = File(...), speech_command: bool = False):
    return _media(file, True, speech_command)


@router.post("/describe")
def describe(file: UploadFile = File(...)):
    return _media(file, False)
