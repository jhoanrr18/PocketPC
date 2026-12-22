import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from fastapi.testclient import TestClient

import pc_agent.main as agent


class AppSettingsTests(unittest.TestCase):
    def setUp(self):
        self.original_token = agent.SETTINGS["token"]
        self.original_settings_path = agent.SETTINGS_PATH
        self.original_media_directory = agent.MEDIA_DIRECTORY
        self.temp_dir = tempfile.TemporaryDirectory()
        directory = Path(self.temp_dir.name)
        agent.SETTINGS["token"] = "test-token-" + ("x" * 40)
        agent.SETTINGS_PATH = directory / "settings.json"
        agent.MEDIA_DIRECTORY = directory / "media"
        self.client = TestClient(agent.app)
        self.headers = {"X-Token": agent.SETTINGS["token"]}

    def tearDown(self):
        agent.SETTINGS["token"] = self.original_token
        agent.SETTINGS_PATH = self.original_settings_path
        agent.MEDIA_DIRECTORY = self.original_media_directory
        self.temp_dir.cleanup()

    def test_desktop_only_counts_active_mobile_sockets(self):
        desktop = {**self.headers, "X-PocketPC-Client": "desktop"}
        mobile = {**self.headers, "X-PocketPC-Client": "mobile"}
        with self.client.websocket_connect("/ws/stats", headers=desktop) as admin:
            self.assertEqual(admin.receive_json()["phones"], 0)
            with self.client.websocket_connect("/ws/stats", headers=mobile) as phone:
                self.assertNotIn("phones", phone.receive_json())
                agent.SETTINGS_CONNECTIONS.broadcast({"test": True})
                event = admin.receive_json()
                self.assertEqual(event["phones"], 1)
            self.assertEqual(agent.SETTINGS_CONNECTIONS.phone_count(), 0)

    def test_get_settings_creates_persistent_defaults(self):
        response = self.client.get("/settings", headers=self.headers)

        self.assertEqual(response.status_code, 200)
        settings = response.json()
        self.assertEqual(settings["theme"]["preset"], "neon")
        self.assertEqual(
            settings["theme"]["colors"],
            ["#00F5D4", "#70DAFF", "#081322"],
        )
        self.assertEqual(settings["background"]["type"], "none")
        self.assertEqual(settings["pages"][0], "dashboard")
        persisted = json.loads(agent.SETTINGS_PATH.read_text())
        self.assertTrue(persisted["widgets"]["showPing"])

    def test_put_settings_persists_and_broadcasts_update(self):
        current_settings = self.client.get("/settings", headers=self.headers).json()
        current_settings["theme"]["preset"] = "custom"
        current_settings["theme"]["colors"] = ["#102030", "#AABBCC"]
        current_settings["pages"] = ["launcher", "dashboard", "settings"]

        with self.client.websocket_connect(
            "/ws/stats",
            headers=self.headers,
        ) as websocket:
            self.assertIn("cpu", websocket.receive_json())
            response = self.client.put(
                "/settings",
                headers=self.headers,
                json=current_settings,
            )
            event = {}
            for _ in range(3):
                message = websocket.receive_json()
                if message.get("type") == "settings_updated":
                    event = message
                    break

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json(), current_settings)
        self.assertEqual(event["type"], "settings_updated")
        self.assertEqual(event["settings"], current_settings)
        self.assertIn("cpu", event)
        self.assertIn("ram", event)
        self.assertEqual(
            json.loads(agent.SETTINGS_PATH.read_text())["theme"]["preset"],
            "custom",
        )

    def test_put_settings_rejects_invalid_colors_and_values(self):
        settings = self.client.get("/settings", headers=self.headers).json()
        settings["theme"]["colors"] = ["not-a-color"]

        invalid_color = self.client.put(
            "/settings",
            headers=self.headers,
            json=settings,
        )
        settings["theme"]["colors"] = ["#112233", "#445566"]
        settings["accessibility"]["textScale"] = 4
        invalid_scale = self.client.put(
            "/settings",
            headers=self.headers,
            json=settings,
        )

        self.assertEqual(invalid_color.status_code, 422)
        self.assertEqual(invalid_scale.status_code, 422)

    def test_cors_allows_authenticated_web_settings_updates(self):
        response = self.client.options(
            "/settings",
            headers={
                "Origin": "http://192.168.1.15:8080",
                "Access-Control-Request-Method": "PUT",
                "Access-Control-Request-Headers": "content-type,x-token",
            },
        )

        self.assertEqual(response.status_code, 200)
        self.assertIn("PUT", response.headers["access-control-allow-methods"])

    def test_upload_and_serve_background(self):
        response = self.client.post(
            "/settings/background",
            headers=self.headers,
            files={"file": ("wallpaper.png", b"image-bytes", "image/png")},
        )

        self.assertEqual(response.status_code, 200)
        settings = response.json()
        filename = settings["background"]["filename"]
        self.assertRegex(filename, r"^[0-9a-f]{32}\.png$")
        self.assertEqual(settings["background"]["type"], "image")
        self.assertEqual((agent.MEDIA_DIRECTORY / filename).read_bytes(), b"image-bytes")

        media_response = self.client.get(f"/media/{filename}", headers=self.headers)
        self.assertEqual(media_response.status_code, 200)
        self.assertEqual(media_response.content, b"image-bytes")
        self.assertEqual(media_response.headers["content-type"], "image/png")

    def test_upload_rejects_unsupported_extension(self):
        response = self.client.post(
            "/settings/background",
            headers=self.headers,
            files={"file": ("wallpaper.bmp", b"image-bytes", "image/bmp")},
        )

        self.assertEqual(response.status_code, 415)
        self.assertFalse(agent.MEDIA_DIRECTORY.exists())

    def test_upload_enforces_image_and_video_size_limits(self):
        with (
            patch.object(agent, "MAX_IMAGE_UPLOAD_BYTES", 4),
            patch.object(agent, "MAX_VIDEO_UPLOAD_BYTES", 4),
        ):
            image_response = self.client.post(
                "/settings/background",
                headers=self.headers,
                files={"file": ("wallpaper.jpg", b"12345", "image/jpeg")},
            )
            video_response = self.client.post(
                "/settings/background",
                headers=self.headers,
                files={"file": ("loop.mp4", b"12345", "video/mp4")},
            )

        self.assertEqual(image_response.status_code, 413)
        self.assertEqual(video_response.status_code, 413)
        self.assertEqual(list(agent.MEDIA_DIRECTORY.iterdir()), [])

    def test_media_rejects_path_traversal(self):
        response = self.client.get(
            "/media/..%5Csettings.json",
            headers=self.headers,
        )

        self.assertEqual(response.status_code, 400)
        self.assertNotIn(b"theme", response.content)

    def test_delete_background_removes_file_and_resets_settings(self):
        upload = self.client.post(
            "/settings/background",
            headers=self.headers,
            files={"file": ("wallpaper.gif", b"gif-bytes", "image/gif")},
        )
        filename = upload.json()["background"]["filename"]
        media_path = agent.MEDIA_DIRECTORY / filename
        self.assertTrue(media_path.is_file())

        response = self.client.delete("/settings/background", headers=self.headers)

        self.assertEqual(response.status_code, 200)
        self.assertFalse(media_path.exists())
        self.assertEqual(response.json()["background"]["type"], "none")
        self.assertIsNone(response.json()["background"]["filename"])

    def test_settings_and_media_endpoints_require_token(self):
        settings = self.client.get("/settings")
        update = self.client.put("/settings", json={})
        upload = self.client.post(
            "/settings/background",
            files={"file": ("wallpaper.png", b"image-bytes", "image/png")},
        )
        delete = self.client.delete("/settings/background")
        media = self.client.get("/media/" + ("a" * 32) + ".png")

        self.assertEqual(settings.status_code, 401)
        self.assertEqual(update.status_code, 401)
        self.assertEqual(upload.status_code, 401)
        self.assertEqual(delete.status_code, 401)
        self.assertEqual(media.status_code, 401)


if __name__ == "__main__":
    unittest.main()
