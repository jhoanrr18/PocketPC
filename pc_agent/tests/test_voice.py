from unittest.mock import AsyncMock, Mock, patch

import pytest
from fastapi.testclient import TestClient

from pc_agent import main, voice


def client(host="127.0.0.1"):
    return TestClient(main.app, client=(host, 2000), headers={"X-Token": main.SETTINGS["token"]})


def send(text, **permissions):
    return client().post("/ai/command", json={"transcript": text, **permissions})


def test_voice_auth():
    data = {"transcript": "uso de CPU", "system": True}
    assert TestClient(main.app).post("/ai/command", json=data).status_code == 401
    assert client("192.168.0.7").post("/ai/command", json=data).status_code == 403


@pytest.mark.parametrize("text", ["Pausa la música", "Abre Steam", "Sube el volumen", "Uso de RAM"])
def test_default_deny(text):
    assert send(text).status_code == 403


@pytest.mark.parametrize("text", ["Apaga el PC", "No subas el volumen", "pon el volumen al 101 %",
                                   "abre cmd /c calc", "sube el volumen y abre Steam", "abre script"])
def test_unknown_commands(text):
    with patch.object(main, "_read_apps", return_value=[{"name": "script", "type": "script", "path": "x.cmd"}]), \
         patch.object(main, "_launch_app_path") as launch, patch.object(voice, "volume") as volume:
        assert send(text, launcher=True, media=True, system=True).status_code == 422
        launch.assert_not_called()
        volume.assert_not_called()


def test_launch_by_name_only():
    apps = [{"name": "Calculadora", "path": "calc.exe", "type": "app"}]
    with patch.object(main, "_read_apps", return_value=apps), patch.object(main, "_launch_app_path") as launch:
        assert send("Abre la calculadora.", launcher=True).status_code == 200
        launch.assert_called_once_with("calc.exe")
        apps.append(apps[0])
        assert send("Abre calculadora", launcher=True).status_code == 422
        assert launch.call_count == 1


@pytest.mark.parametrize("text,action", [("Sube el volumen.", ("up",)), ("Baja el volumen", ("down",)),
    ("Pon el volumen al 50%.", ("set", 50)), ("Volumen al veinte por ciento", ("set", 20)),
    ("Silencia el sonido", ("mute",)), ("Activa el sonido", ("unmute",))])
def test_volume_commands(text, action):
    with patch.object(voice, "volume", return_value="ok") as adjust:
        assert send(text, media=True).status_code == 200
        adjust.assert_called_once_with(*action)


def test_volume_endpoint():
    speaker = Mock()
    endpoint = speaker.EndpointVolume
    endpoint.GetMasterVolumeLevelScalar.return_value = 0.98
    endpoint.GetMute.return_value = 0
    with patch.dict("sys.modules", {"pycaw.pycaw": Mock()}):
        from pycaw.pycaw import AudioUtilities
        AudioUtilities.GetSpeakers.return_value = speaker
        voice.volume("up")
        endpoint.SetMasterVolumeLevelScalar.assert_called_once_with(1.0, None)
        voice.volume("mute")
        endpoint.SetMute.assert_called_once_with(1, None)


def test_media_and_stats():
    with patch.object(main, "media_control", new_callable=AsyncMock) as control:
        assert send("Siguiente canción.", media=True).status_code == 200
        assert control.await_args.args[0].action == "next_track"
    assert send("¿Cuánta RAM estoy usando?", system=True).json()["tool"] == "system.ram"
