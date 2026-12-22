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

    def test_system_ping_requires_token(self):
        response = self.client.get("/system/ping")
        self.assertEqual(response.status_code, 401)

    def test_system_ping_accepts_token(self):
        response = self.client.get(
            "/system/ping",
            headers={"X-Token": SETTINGS["token"]},
        )
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json(), {"pong": True})

    def test_cors_allows_private_flutter_web_origin(self):
        response = self.client.options(
            "/stats",
            headers={
                "Origin": "http://192.168.1.15:8080",
                "Access-Control-Request-Method": "GET",
                "Access-Control-Request-Headers": "x-token",
            },
        )
        self.assertEqual(response.status_code, 200)
        self.assertEqual(
            response.headers["access-control-allow-origin"],
            "http://192.168.1.15:8080",
        )

    def test_cors_rejects_non_lan_origin(self):
        response = self.client.options(
            "/stats",
            headers={
                "Origin": "https://example.com:8080",
                "Access-Control-Request-Method": "GET",
            },
        )
        self.assertEqual(response.status_code, 400)
        self.assertNotIn("access-control-allow-origin", response.headers)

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

    def test_websocket_accepts_token_subprotocol_for_browser(self):
        with self.client.websocket_connect(
            "/ws/stats",
            subprotocols=["pocketpc", f"pocketpc-auth.{SETTINGS['token']}"],
        ) as websocket:
            stats = websocket.receive_json()
            self.assertEqual(websocket.accepted_subprotocol, "pocketpc")
        self.assertIn("cpu", stats)

    def test_websocket_rejects_non_lan_origin(self):
        with self.assertRaises(WebSocketDisconnect) as error:
            with self.client.websocket_connect(
                "/ws/stats",
                headers={
                    "Origin": "https://example.com:8080",
                    "X-Token": SETTINGS["token"],
                },
            ):
                pass
        self.assertEqual(error.exception.code, 1008)


if __name__ == "__main__":
    unittest.main()
