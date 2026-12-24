const fs = require("node:fs");
const path = require("node:path");
const { execFileSync } = require("node:child_process");

const agent = path.resolve(__dirname, "../pc_agent");
const executable = path.join(agent, "dist/verified/PocketPCAgent.exe");
const inputs = [
  "build.ps1",
  "main.py",
  "cactus_ai.py",
  "voice.py",
  "usb_monitor.py",
  "native/Cargo.toml",
  "native/Cargo.lock",
  "native/src/main.rs",
  "icon.ico",
  "logo.png",
  "requirements.txt",
  "requirements-dev.txt",
];
if (
  !fs.existsSync(executable) ||
  inputs.some(
    (file) =>
      fs.statSync(path.join(agent, file)).mtimeMs >
      fs.statSync(executable).mtimeMs,
  )
) {
  execFileSync(
    "powershell.exe",
    [
      "-NoProfile",
      "-File",
      path.join(agent, "build.ps1"),
      "-OutputDirectory",
      "./dist/verified",
    ],
    { cwd: agent, stdio: "inherit", windowsHide: true },
  );
}
if (!fs.statSync(executable).size) throw Error("PocketPCAgent.exe está vacío");
