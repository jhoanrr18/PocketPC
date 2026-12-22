const { app, BrowserWindow, ipcMain, dialog } = require("electron");
const path = require("node:path");
const fs = require("node:fs");
const WebSocket = require("ws");
let win, socket, retry, credentials;
function config(file) {
  const { token, port = 8000 } = JSON.parse(fs.readFileSync(file, "utf8"));
  if (
    typeof token !== "string" ||
    token.length < 32 ||
    !Number.isInteger(port) ||
    port < 1 ||
    port > 65535
  )
    throw Error("Configuración incorrecta");
  return { token, port };
}
function connect() {
  clearTimeout(retry);
  socket?.terminate();
  if (!credentials) return;
  const ws = (socket = new WebSocket(
    "ws://127.0.0.1:" + credentials.port + "/ws/stats",
    {
      headers: { "X-Token": credentials.token, "X-PocketPC-Client": "desktop" },
      handshakeTimeout: 5000,
    },
  ));
  ws.on("error", () => ws.terminate());
  ws.on("open", () => win.webContents.send("stats", { online: true }));
  ws.on("message", (data) => {
    if (ws !== socket || win.isDestroyed()) return;
    try {
      win.webContents.send("stats", JSON.parse(data));
    } catch {
      ws.terminate();
    }
  });
  ws.on("close", () => {
    if (ws !== socket || win.isDestroyed()) return;
    win.webContents.send("stats", null);
    retry = setTimeout(connect, 3000);
  });
}
const routes = {
  settings: ["GET", "/settings"],
  save: ["PUT", "/settings"],
  network: ["GET", "/system/network"],
  ping: ["GET", "/system/ping"],
  qr: ["GET", "/system/pairing-qr"],
  scripts: ["POST", "/system/open-scripts"],
  upload: ["POST", "/settings/background"],
  remove: ["DELETE", "/settings/background"],
  apps: ["GET", "/apps"],
  add: ["POST", "/apps"],
};
ipcMain.handle("request", async (e, key, value) => {
  if (e.senderFrame !== win.webContents.mainFrame)
    throw Error("Origen desconocido");
  if (key === "config") {
    const result = await dialog.showOpenDialog(win, {
      filters: [{ name: "config.json", extensions: ["json"] }],
      properties: ["openFile"],
    });
    if (result.canceled) return false;
    credentials = config(result.filePaths[0]);
    fs.writeFileSync(
      app.getPath("userData") + "/agent-path",
      result.filePaths[0],
    );
    connect();
    return true;
  }
  if (key === "startup") {
    if (value !== undefined && app.isPackaged)
      app.setLoginItemSettings({ openAtLogin: value === true });
    return app.isPackaged ? app.getLoginItemSettings().openAtLogin : null;
  }
  if (!credentials) throw Error("Selecciona el config.json del agente");
  const [method, route] =
    key === "media" &&
    /^[a-f0-9]{32}\.(png|jpg|jpeg|gif|webp|mp4|webm)$/i.test(value)
      ? ["GET", "/media/" + value]
      : routes[key];
  const headers = { "X-Token": credentials.token };
  let body;
  if (key === "upload") {
    body = new FormData();
    body.append("file", new Blob([value.bytes]), value.name);
  } else if (["save", "add"].includes(key)) {
    headers["Content-Type"] = "application/json";
    body = JSON.stringify(value);
  }
  const response = await fetch("http://127.0.0.1:" + credentials.port + route, {
    method,
    headers,
    body,
    redirect: "error",
    signal: AbortSignal.timeout(
      key === "upload" || key === "media" ? 60000 : 8000,
    ),
  });
  if (!response.ok) {
    const detail = await response.json().catch(() => ({}));
    throw Error(
      typeof detail.detail === "string"
        ? detail.detail
        : "Error HTTP " + response.status,
    );
  }
  if (key === "qr" || key === "media")
    return {
      bytes: await response.arrayBuffer(),
      type: response.headers.get("content-type"),
    };
  return response.status === 204 ? null : response.json();
});
app.whenReady().then(async () => {
  const saved = app.getPath("userData") + "/agent-path";
  const base = app.isPackaged
    ? path.dirname(process.execPath)
    : app.getAppPath();
  for (const file of [
    fs.existsSync(saved) && fs.readFileSync(saved, "utf8"),
    path.join(base, "../pc_agent/config.json"),
    path.join(base, "config.json"),
    path.basename(base) === "PocketPCAdmin-win32-x64" &&
      path.join(base, "../../../pc_agent/config.json"),
  ]) {
    if (file && fs.existsSync(file)) {
      try {
        credentials = config(file);
        break;
      } catch {}
    }
  }
  win = new BrowserWindow({
    width: 1220,
    height: 820,
    minWidth: 930,
    minHeight: 620,
    backgroundColor: "#081322",
    autoHideMenuBar: true,
    webPreferences: {
      preload: path.join(__dirname, "preload.cjs"),
      sandbox: true,
      contextIsolation: true,
      nodeIntegration: false,
    },
  });
  win.webContents.setWindowOpenHandler(() => ({ action: "deny" }));
  win.webContents.on("will-navigate", (e) => e.preventDefault());
  await win.loadFile(path.join(__dirname, "../dist/index.html"));
  connect();
});
app.on("window-all-closed", () => app.quit());
