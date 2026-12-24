import socket
import subprocess
from types import SimpleNamespace
from unittest.mock import Mock

from fastapi.testclient import TestClient
import pytest

from pc_agent import main, usb_monitor as usb


@pytest.fixture
def client(monkeypatch):
    monkeypatch.setitem(main.SETTINGS, "token", "local-test")
    return TestClient(main.app, headers={"X-Token": "local-test"})


def test_programs(client, tmp_path, monkeypatch):
    roots = []
    for source, file in [("desktop", "Zulu.lnk"), ("start_menu", "apps/Bravo.lnk"),
                         ("start_menu", "desktop.ini"), ("scripts", "Alpha"),
                         ("scripts", "nested/custom.xyz")]:
        root = tmp_path / source
        path = root / file
        path.parent.mkdir(parents=True, exist_ok=True)
        path.touch()
        roots.append((source, root))
    monkeypatch.setattr(main, "_program_roots", lambda: roots)
    assert TestClient(main.app).get("/programs").status_code == 401
    items = client.get("/programs").json()
    assert [i["name"] for i in items] == ["Alpha", "Bravo", "custom", "Zulu"]
    assert all(set(i) == {"name", "path", "source", "ext"} for i in items)
    assert items[2]["ext"] == ".xyz"
    assert client.get("/programs", headers={"User-Agent": "Dart/3"}).json()[1]["type"] == "app"


def test_steam_id(tmp_path, monkeypatch):
    folder = tmp_path / "steamapps"
    folder.mkdir()
    for num in [11, 12]:
        (folder / f"appmanifest_{num}.acf").write_text('"AppID" "7"\n"name" "Game"')
    (folder / "appmanifest_13.acf").write_text('"name" "Other"')
    monkeypatch.setattr(main, "_steam_library_paths", lambda: [tmp_path])
    assert main._steam_installed_games() == [
        {"appid": "7", "name": "Game"}, {"appid": "13", "name": "Other"}]


def test_console(client, monkeypatch):
    url = "/console/powershell"
    data = {"command": "Write-Output ok"}
    run = Mock(side_effect=[subprocess.TimeoutExpired("powershell", 15),
                            subprocess.CompletedProcess([], 2, "ok", "error")])
    monkeypatch.setattr(main.subprocess, "run", run)
    assert TestClient(main.app).post(url, json=data).status_code == 401
    assert client.post(url, json=data).status_code == 403
    run.assert_not_called()
    monkeypatch.setattr(main, "_desktop_peer", lambda request: True)
    assert client.post(url, json={"command": " "}).status_code == 422
    assert client.post(url, json=data).status_code == 504
    assert client.post(url, json=data).json() == {"stdout": "ok", "stderr": "error", "exit_code": 2}
    assert run.call_args.args[0] == ["powershell", "-NoProfile", "-Command", data["command"]]
    assert run.call_args.kwargs["timeout"] == 15


def test_console_rejects_adb(monkeypatch):
    peer = ("127.0.0.1", 55555)
    server = ("127.0.0.1", 8000)
    request = main.Request({"type": "http", "client": peer, "server": server})
    conn = SimpleNamespace(laddr=peer, raddr=server, pid=42, status="ESTABLISHED")
    monkeypatch.setattr(main.psutil, "net_connections", lambda kind: [conn])
    process = Mock()
    monkeypatch.setattr(main.psutil, "Process", lambda pid: process)
    process.name.return_value = "adb.exe"
    assert not main._desktop_peer(request)
    process.name.return_value = "PocketPCAdmin.exe"
    assert main._desktop_peer(request)


def test_usb(monkeypatch):
    monkeypatch.setattr(usb.shutil, "which", lambda name: None)
    assert usb._probe(9001) == (False, False)
    monkeypatch.setattr(usb.shutil, "which", lambda name: "adb")
    devices = "a\toffline\nb\tunauthorized\nc\tdevice\nemulator-5554\tdevice\n"
    run = Mock(side_effect=[devices, "", "", devices, "UsbFfs tcp:9001 tcp:90",
                            devices, "UsbFfs tcp:9001 tcp:9001", ""])
    monkeypatch.setattr(usb, "_run", run)
    assert usb._probe(9001) == (True, True)
    run.assert_called_with("adb", "-s", "c", "reverse", "--no-rebind", "tcp:9001", "tcp:9001")
    assert usb._probe(9001) == (True, False)
    assert usb._probe(9001) == (True, True)
    assert usb._probe(9001) == (True, False)


def test_tether(monkeypatch):
    addrs = {"Ethernet 3": [SimpleNamespace(family=socket.AF_INET, address="192.168.42.2")],
             "Remote NDIS": [SimpleNamespace(family=socket.AF_INET, address="192.168.42.3")]}
    monkeypatch.setattr(usb, "_tether_names", {"ethernet 3"})
    monkeypatch.setattr(main.psutil, "net_if_addrs", lambda: addrs)
    monkeypatch.setattr(main.psutil, "net_if_stats", lambda: {
        name: SimpleNamespace(isup=name == "Ethernet 3") for name in addrs})
    result = main._system_network_status()
    assert result["usb_ipv4_addresses"] == result["local_ipv4_addresses"] == ["192.168.42.2"]


def test_mobile_layout_and_voice(client, tmp_path, monkeypatch):
    config = tmp_path / "config.json"
    monkeypatch.setattr(main, "CONFIG_PATH", config)
    monkeypatch.setattr(main, "APPS_PATH", tmp_path / "apps.json")
    assert client.post("/mobile/command", json={"transcript":"apagar"}).status_code == 403
    config.write_text('{"pages":["voice","obs","launcher","steam","console","discord"]}')
    assert client.get("/mobile/layout").json()["pages"] == [
        "voice","obs","launcher","steam","console","discord"]
    power = Mock()
    monkeypatch.setattr(main, "power_control", power)
    for text, action in [("apaga el PC","shutdown"),("reiniciar","restart"),("cerrar sesion","logout")]:
        result = client.post("/mobile/command", json={"transcript":text}).json()
        assert result["requires_confirmation"] and result["action"] == action
    power.assert_not_called()
    assert client.post("/mobile/command", json={"transcript":"uso de ram","system":True}).status_code == 200
    monkeypatch.setattr(main.cactus_ai, "transcribe", lambda file,speech_command: {"text":"ok"})
    assert client.post("/mobile/transcribe", files={"file":("clip.wav", b"mock")}).json()=={"text":"ok"}


@pytest.mark.skipif(not main.INDEXER.is_file(), reason="Run cargo build --release first")
def test_native_matches_python(tmp_path, monkeypatch):
    roots = [("scripts", tmp_path / "Música"), ("desktop", tmp_path / "Desk")]
    for _, root in roots:
        root.mkdir()
        for name in ("Árbol.LNK", "test.py", "readme", "list.txt"):
            (root / name).touch()
    monkeypatch.setattr(main, "_program_roots", lambda: roots)
    assert main._native_index(roots) is not None
    assert main._scan_programs() == main._python_programs()
    folder = tmp_path / "steamapps"
    folder.mkdir()
    (folder / "appmanifest_11.acf").write_text(
        '"AppState" { "AppID" "32" "name" "Juego de acción" }', encoding="utf8")
    monkeypatch.setattr(main, "_steam_library_paths", lambda: [tmp_path])
    assert main._steam_installed_games() == main._python_steam_games([tmp_path])
