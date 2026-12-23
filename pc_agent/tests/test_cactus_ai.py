import io
import wave
from pathlib import Path
from unittest.mock import patch

from fastapi.testclient import TestClient
from PIL import Image

from pc_agent.main import SETTINGS, app


def local():
    return TestClient(app, client=("127.0.0.1", 1234), headers={"X-Token": SETTINGS["token"]})


def test_auth_and_local_only():
    query = {"prompt": "Weather in Lagos?"}
    assert TestClient(app).post("/ai/weather", json=query).status_code == 401
    remote = TestClient(app, client=("192.168.1.23", 1234))
    assert remote.post("/ai/weather", headers={"X-Token": SETTINGS["token"]}, json=query).status_code == 403


def test_demo():
    with patch("cactus.Cactus") as agent, patch("cactus.tool", lambda f: f):
        def run(prompt):
            assert "Lagos" in prompt
            return {"results": [agent.call_args.kwargs["tools"][0]("Lagos")]}
        agent.return_value.__enter__.return_value.run.side_effect = run
        result = local().post("/ai/weather", json={"prompt": "Weather in Lagos?"})
        assert result.json() == {"demo": True, "results": [{"city": "Lagos", "temp_c": 27, "sky": "clear"}]}


def test_media_validation_and_cleanup():
    client = local()
    for route in ("transcribe", "describe"):
        assert client.post("/ai/" + route, files={"file": b"invalid"}).status_code == 422
    audio = io.BytesIO()
    with wave.open(audio, "wb") as wav:
        wav.setparams((1, 2, 16000, 0, "NONE", ""))
        wav.writeframes(bytes(3200))
    with patch("cactus.transcribe", return_value={"text": "hola"}) as transcribe:
        assert client.post("/ai/transcribe", files={"file": audio.getvalue()}).json() == {"text": "hola"}
        assert not Path(transcribe.call_args.args[0]).exists()
    image = io.BytesIO()
    Image.new("RGB", (8, 8)).save(image, "JPEG")
    with patch("cactus.Mirage") as mirage:
        describe = mirage.return_value.describe
        describe.return_value = "square"
        assert client.post("/ai/describe", files={"file": image.getvalue()}).json() == {"description": "square"}
        assert not Path(describe.call_args.args[0]).exists()
