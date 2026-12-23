from unittest.mock import AsyncMock, patch

from fastapi.testclient import TestClient

from pc_agent import main


def test_desktop_view_selects_only_requested_data():
    headers = {"X-Token": main.SETTINGS["token"], "X-PocketPC-Client": "desktop"}
    with (
        patch.object(main, "_read_media_metadata", AsyncMock(return_value={"available": False})),
        TestClient(main.app).websocket_connect("/ws/stats", headers=headers) as ws,
    ):
        assert "cpu" in ws.receive_json()
        ws.send_json({"type": "view", "view": "presence"})
        assert set(ws.receive_json()) == {"phones"}
        ws.send_json({"type": "view", "view": "media"})
        assert set(ws.receive_json()) == {"phones", "media"}
        ws.send_json({"type": "view", "view": "idle"})
        ws.send_json({"type": "view", "view": "stats"})
        stats = ws.receive_json()
        assert "cpu" in stats and "media" not in stats
        assert stats["hilos_activos"] > 0


def test_process_samples_are_shared_and_cpu_uses_elapsed_time(monkeypatch):
    monkeypatch.setattr(main, "_process_sample", None)
    monkeypatch.setattr(main, "_process_rows", [])
    monkeypatch.setattr(main, "PROCESS_SAMPLE_INTERVAL", 0)
    monkeypatch.setattr(main.psutil, "cpu_count", lambda: 2)
    now = main.time.monotonic()
    with patch.object(main, "_sample_processes", side_effect=[
        (now - 1, {(42, 1): (0.5, 0, "Example")}),
        (now, {(42, 1): (1, 2 * 1024**2, "Example")}),
    ]) as sample:
        first = main._top_processes()
        assert first == [{"pid": 42, "name": "Example", "cpu": 25.0, "ram_mb": 2.0}]
        assert main._top_processes() == first
        assert sample.call_count == 2
