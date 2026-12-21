import unittest

from fastapi.testclient import TestClient
from starlette.websockets import WebSocketDisconnect

from pc_agent.main import SETTINGS, app


class TokenAuthTests(unittest.TestCase):
    def setUp(self):
        self.original_token = SETTINGS["token"]
        SETTINGS["token"] = "test-token-" + ("x" * 40)
        self.client = TestClient(app)

    def tearDown(self):
        SETTINGS["token"] = self.original_token

    def test_stats_requires_token(self):
        response = self.client.get("/stats")
        self.assertEqual(response.status_code, 401)

    def test_stats_accepts_token(self):
        response = self.client.get(
            "/stats",
            headers={"X-Token": SETTINGS["token"]},
        )
        self.assertEqual(response.status_code, 200)
        self.assertIn("cpu", response.json())

    def test_websocket_rejects_missing_token(self):
        with self.assertRaises(WebSocketDisconnect) as error:
            with self.client.websocket_connect("/ws/stats"):
                pass
        self.assertEqual(error.exception.code, 1008)

    def test_websocket_accepts_token(self):
        with self.client.websocket_connect(
            "/ws/stats",
            headers={"X-Token": SETTINGS["token"]},
        ) as websocket:
            stats = websocket.receive_json()
        self.assertIn("cpu", stats)


if __name__ == "__main__":
    unittest.main()
