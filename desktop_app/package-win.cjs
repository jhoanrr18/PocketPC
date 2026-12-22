const fs = require("node:fs");
const path = require("node:path");
const electron = require("electron");
const out = path.resolve("release/PocketPCAdmin-win32-x64");
const app = path.join(out, "resources/app");
fs.cpSync(path.dirname(electron), out, { recursive: true });
fs.renameSync(
  path.join(out, "electron.exe"),
  path.join(out, "PocketPCAdmin.exe"),
);
for (const file of ["package.json", "electron", "dist", "node_modules/ws"]) {
  fs.cpSync(file, path.join(app, file), { recursive: true });
}
console.log(out);
