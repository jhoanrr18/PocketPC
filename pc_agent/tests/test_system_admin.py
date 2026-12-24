import io
import socket
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

from fastapi.testclient import TestClient
from PIL import Image

import pc_agent.main as agent


class SystemAdminTests(unittest.TestCase):
    def setUp(self):
        self.original_token = agent.SETTINGS["token"]
        agent.SETTINGS["token"] = "test-token-" + ("x" * 40)
        self.client = TestClient(agent.app)
        self.headers = {"X-Token": agent.SETTINGS["token"]}

    def tearDown(self):
        agent.SETTINGS["token"] = self.original_token

    def test_network_status_requires_token(self):
        response = self.client.get("/system/network")

        self.assertEqual(response.status_code, 401)

    def test_network_status_reports_active_local_and_tailscale_addresses(self):
        addresses = {
            "Wi-Fi": [
                SimpleNamespace(family=socket.AF_INET, address="192.168.1.25")
            ],
            "Tailscale": [
                SimpleNamespace(family=socket.AF_INET, address="100.90.10.5")
            ],
            "Inactive": [
                SimpleNamespace(family=socket.AF_INET, address="10.0.0.8")
            ],
        }
        interface_stats = {
            "Wi-Fi": SimpleNamespace(isup=True),
            "Tailscale": SimpleNamespace(isup=True),
            "Inactive": SimpleNamespace(isup=False),
        }
        with (
            patch.object(agent.psutil, "net_if_addrs", return_value=addresses),
            patch.object(agent.psutil, "net_if_stats", return_value=interface_stats),
        ):
            response = self.client.get("/system/network", headers=self.headers)

        self.assertEqual(response.status_code, 200)
        self.assertEqual(
            response.json(),
            {
                "usb_available": False,
                "usb_connected": False,
                "usb_ipv4_addresses": [],
                "local_ipv4": "192.168.1.25",
                "local_ipv4_addresses": ["192.168.1.25"],
                "port": agent.SETTINGS["port"],
                "tailscale_active": True,
                "tailscale_ipv4": "100.90.10.5",
            },
        )

    def test_qr_prefers_wifi_over_wsl_even_without_internet(self):
        addresses = {
            "vEthernet (WSL)": [SimpleNamespace(family=socket.AF_INET, address="172.22.16.1")],
            "Wi-Fi": [SimpleNamespace(family=socket.AF_INET, address="192.168.1.102")],
        }
        with (
            patch.object(agent.psutil, "net_if_addrs", return_value=addresses),
            patch.object(agent.psutil, "net_if_stats", return_value={k: SimpleNamespace(isup=True) for k in addresses}),
            patch.object(agent, "_preferred_ipv4", return_value=None),
            patch.object(agent, "_pairing_qr", wraps=agent._pairing_qr) as qr,
        ):
            self.assertEqual(agent._local_ipv4_addresses()[0], "192.168.1.102")
            self.assertEqual(self.client.get("/system/pairing-qr", headers=self.headers).status_code, 200)
            qr.assert_called_once_with("192.168.1.102")

    def test_default_route_wins_over_lower_numbered_adapter(self):
        addresses = {
            "Ethernet": [SimpleNamespace(family=socket.AF_INET, address="10.0.0.4")],
            "Wi-Fi": [SimpleNamespace(family=socket.AF_INET, address="192.168.1.102")],
        }
        with (
            patch.object(agent.psutil, "net_if_addrs", return_value=addresses),
            patch.object(agent.psutil, "net_if_stats", return_value={k: SimpleNamespace(isup=True) for k in addresses}),
            patch.object(agent, "_preferred_ipv4", return_value="192.168.1.102"),
        ):
            self.assertEqual(agent._system_network_status()["local_ipv4"], "192.168.1.102")

    def test_pairing_qr_requires_token_and_returns_png(self):
        with patch.object(
            agent,
            "_system_network_status",
            return_value={"local_ipv4": "192.168.1.25"},
        ):
            unauthorized = self.client.get("/system/pairing-qr")
            response = self.client.get(
                "/system/pairing-qr",
                headers=self.headers,
            )

        self.assertEqual(unauthorized.status_code, 401)
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.headers["content-type"], "image/png")
        image = Image.open(io.BytesIO(response.content))
        self.assertEqual(image.format, "PNG")

    def test_open_scripts_requires_token(self):
        response = self.client.post("/system/open-scripts")

        self.assertEqual(response.status_code, 401)

    def test_open_scripts_rejects_non_windows(self):
        with patch.object(agent.os, "name", "posix"):
            response = self.client.post(
                "/system/open-scripts",
                headers=self.headers,
            )

        self.assertEqual(response.status_code, 501)

    def test_open_scripts_reports_missing_directory(self):
        with (
            tempfile.TemporaryDirectory() as temporary_directory,
            patch.object(
                agent,
                "SCRIPTS_DIRECTORY",
                Path(temporary_directory) / "missing",
            ),
            patch.object(agent.os, "name", "nt"),
        ):
            response = self.client.post(
                "/system/open-scripts",
                headers=self.headers,
            )

        self.assertEqual(response.status_code, 404)

    def test_open_scripts_opens_only_the_scripts_directory(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            scripts_directory = Path(temporary_directory) / "scripts"
            scripts_directory.mkdir()
            with (
                patch.object(agent, "SCRIPTS_DIRECTORY", scripts_directory),
                patch.object(agent.os, "name", "nt"),
                patch.object(agent.os, "startfile", create=True) as startfile,
            ):
                response = self.client.post(
                    "/system/open-scripts",
                    headers=self.headers,
                )

        self.assertEqual(response.status_code, 200)
        startfile.assert_called_once_with(str(scripts_directory))


if __name__ == "__main__":
    unittest.main()
