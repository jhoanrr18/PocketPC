import unittest
from unittest.mock import patch

from fastapi.testclient import TestClient

import pc_agent.main as agent


class SystemActionTests(unittest.TestCase):
    def setUp(self):
        self.original_token = agent.SETTINGS["token"]
        agent.SETTINGS["token"] = "test-token-" + ("x" * 40)
        self.client = TestClient(agent.app)
        self.headers = {"X-Token": agent.SETTINGS["token"]}

    def tearDown(self):
        agent.SETTINGS["token"] = self.original_token

    def test_scheduled_power_actions_use_fixed_commands(self):
        commands = {
            "shutdown": ["shutdown", "/s", "/t", "30"],
            "restart": ["shutdown", "/r", "/t", "30"],
            "cancel": ["shutdown", "/a"],
        }
        with patch("pc_agent.main.subprocess.Popen") as popen:
            for action, command in commands.items():
                response = self.client.post(
                    "/action/power",
                    headers=self.headers,
                    json={"action": action},
                )
                self.assertEqual(response.status_code, 200)
                self.assertEqual(popen.call_args.args[0], command)
            self.assertEqual(popen.call_count, len(commands))

    def test_rejects_unknown_power_action(self):
        response = self.client.post(
            "/action/power",
            headers=self.headers,
            json={"action": "custom command"},
        )
        self.assertEqual(response.status_code, 400)

    def test_media_requires_token(self):
        response = self.client.post(
            "/action/media",
            json={"action": "play_pause"},
        )
        self.assertEqual(response.status_code, 401)


if __name__ == "__main__":
    unittest.main()
