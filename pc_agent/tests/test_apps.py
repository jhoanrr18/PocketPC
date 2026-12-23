import json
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
        self.original_scripts_directory = agent.SCRIPTS_DIRECTORY
        agent.SETTINGS["token"] = "test-token-" + ("x" * 40)
        self.temp_dir = tempfile.TemporaryDirectory()
        agent.APPS_PATH = Path(self.temp_dir.name) / "apps.json"
        agent.SCRIPTS_DIRECTORY = Path(self.temp_dir.name) / "scripts"
        agent.SCRIPTS_DIRECTORY.mkdir()
        self.client = TestClient(agent.app)

    def tearDown(self):
        agent.SETTINGS["token"] = self.original_token
        agent.APPS_PATH = self.original_apps_path
        agent.SCRIPTS_DIRECTORY = self.original_scripts_directory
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

        with (
            patch("pc_agent.main.subprocess.Popen") as popen,
            patch.object(agent.os, "startfile", create=True) as startfile,
        ):
            response = self.client.post(
                "/action/open",
                headers=headers,
                json={"app": app_item["id"]},
            )
        self.assertEqual(response.status_code, 200)
        if agent.os.name == "nt":
            startfile.assert_called_once_with(str(executable.resolve()))
        else:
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

    def test_discover_returns_start_menu_apps_and_approved_scripts(self):
        script = agent.SCRIPTS_DIRECTORY / "backup.py"
        script.write_text("print('backup')", encoding="utf-8")
        (agent.SCRIPTS_DIRECTORY / "notes.txt").touch()
        start_menu_app = {
            "id": "vscode",
            "name": "Visual Studio Code",
            "type": "app",
            "path": r"C:\Apps\Code.exe",
        }

        with patch(
            "pc_agent.main._discover_start_menu_apps",
            return_value=[start_menu_app],
        ):
            response = self.client.get(
                "/discover",
                headers={"X-Token": agent.SETTINGS["token"]},
            )

        self.assertEqual(response.status_code, 200)
        discovered = response.json()
        self.assertIn(start_menu_app, discovered)
        script_item = next(item for item in discovered if item["type"] == "script")
        self.assertEqual(script_item["name"], "backup")
        self.assertEqual(script_item["path"], str(script.resolve()))
        self.assertNotIn("notes", [item["name"] for item in discovered])

    def test_discover_requires_token(self):
        self.assertEqual(self.client.get("/discover").status_code, 401)

    def test_add_and_launch_approved_script_without_arguments(self):
        script = agent.SCRIPTS_DIRECTORY / "backup.py"
        script.write_text("print('backup')", encoding="utf-8")
        headers = {"X-Token": agent.SETTINGS["token"]}

        created = self.client.post(
            "/apps",
            headers=headers,
            json={
                "name": "Backup",
                "path": str(script),
                "type": "script",
                "script_approved": True,
            },
        )
        self.assertEqual(created.status_code, 201)
        script_item = created.json()

        with (
            patch("pc_agent.main.shutil.which", return_value=r"C:\Python\python.exe"),
            patch("pc_agent.main.subprocess.Popen") as popen,
        ):
            response = self.client.post(
                "/action/open",
                headers=headers,
                json={"app": script_item["id"]},
            )

        self.assertEqual(response.status_code, 200)
        popen.assert_called_once_with(
            [r"C:\Python\python.exe", str(script.resolve())],
            cwd=str(agent.SCRIPTS_DIRECTORY.resolve()),
        )

    def test_powershell_script_uses_fixed_interpreter_arguments(self):
        script = agent.SCRIPTS_DIRECTORY / "cleanup.ps1"
        script.write_text("Write-Output 'cleanup'", encoding="utf-8")
        headers = {"X-Token": agent.SETTINGS["token"]}
        created = self.client.post(
            "/apps",
            headers=headers,
            json={
                "name": "Cleanup",
                "path": str(script),
                "type": "script",
                "script_approved": True,
            },
        )
        self.assertEqual(created.status_code, 201)

        with (
            patch(
                "pc_agent.main.shutil.which",
                return_value=r"C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe",
            ),
            patch("pc_agent.main.subprocess.Popen") as popen,
        ):
            response = self.client.post(
                "/action/open",
                headers=headers,
                json={"app": created.json()["id"]},
            )

        self.assertEqual(response.status_code, 200)
        popen.assert_called_once_with(
            [
                r"C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe",
                "-NoLogo",
                "-NoProfile",
                "-NonInteractive",
                "-File",
                str(script.resolve()),
            ],
            cwd=str(agent.SCRIPTS_DIRECTORY.resolve()),
        )

    def test_batch_script_uses_file_association_without_arguments(self):
        script = agent.SCRIPTS_DIRECTORY / "cleanup.bat"
        script.write_text("@echo off", encoding="utf-8")
        headers = {"X-Token": agent.SETTINGS["token"]}
        created = self.client.post(
            "/apps",
            headers=headers,
            json={
                "name": "Cleanup",
                "path": str(script),
                "type": "script",
                "script_approved": True,
            },
        )
        self.assertEqual(created.status_code, 201)

        with patch.object(agent.os, "startfile", create=True) as startfile:
            response = self.client.post(
                "/action/open",
                headers=headers,
                json={"app": created.json()["id"]},
            )

        self.assertEqual(response.status_code, 200)
        startfile.assert_called_once_with(str(script.resolve()))

    def test_missing_approved_script_can_be_removed_from_catalog(self):
        script = agent.SCRIPTS_DIRECTORY / "temporary.py"
        script.write_text("pass", encoding="utf-8")
        headers = {"X-Token": agent.SETTINGS["token"]}
        created = self.client.post(
            "/apps",
            headers=headers,
            json={
                "name": "Temporary",
                "path": str(script),
                "type": "script",
                "script_approved": True,
            },
        )
        self.assertEqual(created.status_code, 201)
        script.unlink()

        listed = self.client.get("/apps", headers=headers)
        self.assertEqual(listed.status_code, 200)
        deleted = self.client.delete(
            f"/apps/{created.json()['id']}",
            headers=headers,
        )
        self.assertEqual(deleted.status_code, 200)

    def test_rejects_script_outside_approved_directory(self):
        outside_script = Path(self.temp_dir.name) / "outside.py"
        outside_script.touch()
        response = self.client.post(
            "/apps",
            headers={"X-Token": agent.SETTINGS["token"]},
            json={
                "name": "Outside",
                "path": str(outside_script),
                "type": "script",
                "script_approved": True,
            },
        )
        self.assertEqual(response.status_code, 400)

    def test_requires_explicit_approval_to_add_script(self):
        script = agent.SCRIPTS_DIRECTORY / "backup.py"
        script.write_text("pass", encoding="utf-8")
        response = self.client.post(
            "/apps",
            headers={"X-Token": agent.SETTINGS["token"]},
            json={"name": "Backup", "path": str(script), "type": "script"},
        )
        self.assertEqual(response.status_code, 400)

    def test_catalog_requires_token(self):
        self.assertEqual(self.client.get("/apps").status_code, 401)

    def test_legacy_catalog_entries_default_to_app_type(self):
        executable = Path(self.temp_dir.name) / "legacy.exe"
        agent.APPS_PATH.write_text(
            json.dumps(
                [{"id": "legacy", "name": "Legacy", "path": str(executable)}]
            ),
            encoding="utf-8",
        )

        response = self.client.get(
            "/apps",
            headers={"X-Token": agent.SETTINGS["token"]},
        )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()[0]["type"], "app")


if __name__ == "__main__":
    unittest.main()
