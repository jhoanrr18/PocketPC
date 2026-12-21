import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from fastapi.testclient import TestClient

import pc_agent.main as agent


class AppCatalogTests(unittest.TestCase):
    def setUp(self):
        self.original_token = agent.SETTINGS["token"]
        self.original_apps_path = agent.APPS_PATH
        agent.SETTINGS["token"] = "test-token-" + ("x" * 40)
        self.temp_dir = tempfile.TemporaryDirectory()
        agent.APPS_PATH = Path(self.temp_dir.name) / "apps.json"
        self.client = TestClient(agent.app)

    def tearDown(self):
        agent.SETTINGS["token"] = self.original_token
        agent.APPS_PATH = self.original_apps_path
        self.temp_dir.cleanup()

    def test_create_list_open_and_delete_executable(self):
        headers = {"X-Token": agent.SETTINGS["token"]}
        executable = Path(self.temp_dir.name) / "custom.exe"
        executable.touch()

        created = self.client.post(
            "/apps",
            headers=headers,
            json={"name": "Custom", "path": str(executable)},
        )
        self.assertEqual(created.status_code, 201)
        app_item = created.json()

        listed = self.client.get("/apps", headers=headers)
        self.assertIn(app_item, listed.json())

        with patch("pc_agent.main.subprocess.Popen") as popen:
            response = self.client.post(
                "/action/open",
                headers=headers,
                json={"app": app_item["id"]},
            )
        self.assertEqual(response.status_code, 200)
        popen.assert_called_once_with([str(executable.resolve())])

        deleted = self.client.delete(f"/apps/{app_item['id']}", headers=headers)
        self.assertEqual(deleted.status_code, 200)
        self.assertNotIn(app_item, self.client.get("/apps", headers=headers).json())

    def test_rejects_non_executable_script(self):
        response = self.client.post(
            "/apps",
            headers={"X-Token": agent.SETTINGS["token"]},
            json={"name": "Script", "path": "test.ps1"},
        )
        self.assertEqual(response.status_code, 400)

    def test_catalog_requires_token(self):
        self.assertEqual(self.client.get("/apps").status_code, 401)


if __name__ == "__main__":
    unittest.main()
