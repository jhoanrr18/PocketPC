import tempfile
import threading
import time
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import Mock, patch

from PIL import Image

import pc_agent.main as agent


class TrayTests(unittest.TestCase):
    def test_create_tray_image_returns_an_in_memory_icon(self):
        image = agent._create_tray_image()

        self.assertIsInstance(image, Image.Image)
        self.assertEqual(image.size, (64, 64))
        self.assertEqual(image.mode, "RGBA")

    def test_toggle_console_hides_or_shows_the_console(self):
        kernel32 = Mock()
        kernel32.GetConsoleWindow.return_value = 123
        user32 = Mock()
        user32.IsWindowVisible.side_effect = [True, False]
        windll = SimpleNamespace(kernel32=kernel32, user32=user32)

        with patch.object(agent.ctypes, "windll", windll, create=True):
            agent._toggle_console()
            agent._toggle_console()

        self.assertEqual(
            user32.ShowWindow.call_args_list,
            [((123, 0),), ((123, 5),)],
        )

    def test_open_scripts_directory_creates_and_opens_it(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            scripts_directory = Path(temporary_directory) / "scripts"
            with (
                patch.object(agent, "SCRIPTS_DIRECTORY", scripts_directory),
                patch.object(agent.os, "startfile", create=True) as startfile,
            ):
                agent._open_scripts_directory()

                self.assertTrue(scripts_directory.is_dir())
                startfile.assert_called_once_with(str(scripts_directory))

    def test_exit_requests_server_shutdown_and_stops_icon(self):
        server = SimpleNamespace(should_exit=False)
        icon = Mock()

        agent._exit_from_menu(icon, None, server)

        self.assertTrue(server.should_exit)
        icon.stop.assert_called_once_with()

    def test_run_with_tray_stops_server_when_exit_is_selected(self):
        server_started = threading.Event()
        servers = []
        icons = []

        class FakeServer:
            def __init__(self, config):
                self.should_exit = False
                self.started = False
                servers.append(self)

            def run(self):
                self.started = True
                server_started.set()
                while not self.should_exit:
                    time.sleep(0.001)

        class FakeMenuItem:
            def __init__(self, text, action):
                self.text = text
                self.action = action

        class FakeMenu:
            def __init__(self, *items):
                self.items = items

        class FakeIcon:
            def __init__(self, name, image, title, menu):
                self.menu = menu
                self.stopped = False
                icons.append(self)

            def run(self):
                if not server_started.wait(timeout=1):
                    raise AssertionError("The server did not start")
                item = self.menu.items[-1]
                item.action(self, item)

            def stop(self):
                self.stopped = True

        with (
            patch.object(agent.uvicorn, "Server", FakeServer),
            patch.object(agent.pystray, "Icon", FakeIcon),
            patch.object(agent.pystray, "Menu", FakeMenu),
            patch.object(agent.pystray, "MenuItem", FakeMenuItem),
        ):
            agent.run_with_tray()

        self.assertTrue(server_started.is_set())
        self.assertTrue(servers[0].should_exit)
        self.assertTrue(icons[0].stopped)


if __name__ == "__main__":
    unittest.main()
