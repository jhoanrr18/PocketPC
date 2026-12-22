import io
import json
import unittest
from unittest.mock import patch

import pc_agent.main as agent


class PairingTests(unittest.TestCase):
    def test_pairing_qr_encodes_local_address_port_and_token(self):
        ip = "192.168.1.15"
        qr = agent._pairing_qr(ip)

        payload = json.loads(agent._pairing_payload(ip))
        self.assertEqual(payload["ip"], ip)
        self.assertEqual(payload["port"], agent.SETTINGS["port"])
        self.assertEqual(payload["token"], agent.SETTINGS["token"])
        self.assertTrue(qr.get_matrix())

    def test_legacy_windows_console_does_not_abort_startup(self):
        class LegacyConsole(io.TextIOWrapper):
            def isatty(self):
                return True

        output = LegacyConsole(io.BytesIO(), encoding="cp1252")
        with (
            patch.object(agent.sys, "stdout", output),
            patch.object(agent, "_local_ipv4_addresses", return_value=["192.168.1.15"]),
            self.assertLogs(agent.logger, level="WARNING"),
        ):
            agent.print_pairing_qr()

    def test_terminal_generator_prints_qr_without_plain_token(self):
        class InteractiveOutput(io.StringIO):
            def isatty(self):
                return True

        output = InteractiveOutput()
        with (
            patch.object(agent.sys, "stdout", output),
            patch.object(agent, "_local_ipv4_addresses", return_value=["192.168.1.15"]),
        ):
            agent.print_pairing_qr()

        self.assertIn("Escanea este QR", output.getvalue())
        self.assertNotIn(agent.SETTINGS["token"], output.getvalue())


if __name__ == "__main__":
    unittest.main()
