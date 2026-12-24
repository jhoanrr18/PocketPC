"""Optional Android USB detection. No subprocess runs on the HTTP request path."""
import os
import re
import shutil
import subprocess
import threading

_state = (False, False)
_tether_names = frozenset()
_tether = re.compile(r"rndis|remote\s*ndis|usb.*(?:tether|compartid)|android.*usb.*ethernet", re.I)


def status():
    available, connected = _state
    return {"usb_available": available, "usb_connected": connected}


def is_tether(name):
    return name.casefold() in _tether_names or bool(_tether.search(name))


def _adapter_names():
    """Resolve Windows aliases such as Ethernet 3 from the driver description."""
    if os.name != "nt":
        return
    import winreg
    base = r"SYSTEM\CurrentControlSet\Control"
    group = "{4d36e972-e325-11ce-bfc1-08002be10318}"
    with winreg.OpenKey(winreg.HKEY_LOCAL_MACHINE, rf"{base}\Class\{group}") as drivers:
        for index in range(winreg.QueryInfoKey(drivers)[0]):
            try:
                with winreg.OpenKey(drivers, winreg.EnumKey(drivers, index)) as driver:
                    desc = winreg.QueryValueEx(driver, "DriverDesc")[0]
                    if not _tether.search(desc):
                        continue
                    guid = winreg.QueryValueEx(driver, "NetCfgInstanceId")[0]
                path = rf"{base}\Network\{group}\{guid}\Connection"
                with winreg.OpenKey(winreg.HKEY_LOCAL_MACHINE, path) as connection:
                    yield winreg.QueryValueEx(connection, "Name")[0].casefold()
            except OSError:
                continue


def _run(*args):
    try:
        result = subprocess.run(
            list(args), capture_output=True, text=True, errors="replace", timeout=4,
            creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
        )
        if result.returncode == 0:
            return result.stdout
    except (OSError, subprocess.TimeoutExpired):
        pass
    return None


def _probe(port):
    adb = shutil.which("adb")
    if not adb:
        return False, False
    target = f"tcp:{port}"
    connected = False
    for line in (_run(adb, "devices") or "").splitlines():
        fields = line.split()
        if len(fields) != 2 or fields[1] != "device":
            continue
        serial = fields[0]
        if ":" in serial or serial.startswith("emulator-") or "_adb-tls" in serial:
            continue
        reverse = (adb, "-s", serial, "reverse")
        mappings = _run(*reverse, "--list")
        if mappings is None:
            continue
        destinations = {parts[-2]: parts[-1] for row in mappings.splitlines()
                        if len(parts := row.split()) >= 2}
        if target in destinations:
            connected |= destinations[target] == target
        elif _run(*reverse, "--no-rebind", target, target) is not None:
            connected = True
    return True, connected


class Monitor(threading.Thread):
    def __init__(self, port):
        super().__init__(name="pocket-pc-usb", daemon=True)
        self.port = port
        self.done = threading.Event()

    def run(self):
        global _state, _tether_names
        while not self.done.is_set():
            try:
                names = frozenset(_adapter_names())
            except OSError:
                names = frozenset()
            state = _probe(self.port)
            if self.done.is_set():
                return
            _tether_names = names
            _state = state
            self.done.wait(5)

    def stop(self):
        global _state, _tether_names
        self.done.set()
        _state = (False, False)
        _tether_names = frozenset()
