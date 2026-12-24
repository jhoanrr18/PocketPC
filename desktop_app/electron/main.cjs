const {
  app,
  BrowserWindow,
  ipcMain,
  dialog,
  Tray,
  Menu,
  nativeImage,
  shell,
  session,
} = require("electron");
const path = require("node:path");
const fs = require("node:fs");
const WebSocket = require("ws");
const { pageLayout, editShortcut } = require("./catalog.cjs");
let win, socket, retry, credentials, agent, agentLaunchPromise, tray;
const startup = Promise.withResolvers();
const APP_ICON_PATH = path.join(__dirname, "icon.png");
function appIcon() {
  if (fs.existsSync(APP_ICON_PATH)) {
    const img = nativeImage.createFromPath(APP_ICON_PATH);
    if (!img.isEmpty()) return img;
  }
  return undefined;
}
function bundledAgentPath() {
  return path.join(process.resourcesPath, "PocketPCAgent.exe");
}
function hasBundledAgent() {
  return app.isPackaged && fs.existsSync(bundledAgentPath());
}
async function pingCredentials(creds) {
  if (!creds) return false;
  try {
    const pong = await fetch(
      "http://127.0.0.1:" + creds.port + "/system/ping",
      {
        headers: { "X-Token": creds.token },
        redirect: "error",
        signal: AbortSignal.timeout(1000),
      },
    );
    return pong.ok;
  } catch {
    return false;
  }
}
function agentDirectory() {
  return path.join(app.getPath("userData"), "agent");
}
const DEFAULT_PREFERENCES = {
  language: "es",
  timeFormat: "24",
  temperature: "c",
  startMinimized: false,
  closeToTray: false,
  notifyConnect: true,
  notifyUpdates: true,
};
function preferencesPath() {
  return path.join(app.getPath("userData"), "preferences.json");
}
function readPreferences() {
  try {
    const data = JSON.parse(fs.readFileSync(preferencesPath(), "utf8"));
    return { ...DEFAULT_PREFERENCES, ...data };
  } catch {
    return { ...DEFAULT_PREFERENCES };
  }
}
function writePreferences(patch) {
  const next = { ...readPreferences(), ...patch };
  fs.writeFileSync(preferencesPath(), JSON.stringify(next, null, 2) + "\n");
  return next;
}
function activeConfigPath() {
  const saved = app.getPath("userData") + "/agent-path";
  if (fs.existsSync(saved)) {
    const file = fs.readFileSync(saved, "utf8");
    if (file && fs.existsSync(file)) return file;
  }
  const local = path.join(agentDirectory(), "config.json");
  if (fs.existsSync(local)) return local;
  if (!app.isPackaged) {
    const dev = path.resolve(app.getAppPath(),"../pc_agent/config.json");
    if (fs.existsSync(dev)) return dev;
  }
  return null;
}
function trayIcon() {
  const icon = appIcon();
  if (icon) return icon.resize({ width: 16, height: 16 });
  const size = 16;
  const buffer = Buffer.alloc(size * size * 4);
  const center = (size - 1) / 2;
  const radius = size / 2 - 1;
  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      const dx = x - center;
      const dy = y - center;
      if (dx * dx + dy * dy > radius * radius) continue;
      const index = (y * size + x) * 4;
      buffer[index] = 0xd4; // B
      buffer[index + 1] = 0xf5; // G
      buffer[index + 2] = 0x00; // R
      buffer[index + 3] = 0xff; // A
    }
  }
  return nativeImage.createFromBitmap(buffer, { width: size, height: size });
}
function showWindow() {
  if (!win || win.isDestroyed()) return;
  win.show();
  win.focus();
}
function createTray() {
  if (tray) return;
  tray = new Tray(trayIcon());
  tray.setToolTip("Pocket PC Admin");
  tray.setContextMenu(
    Menu.buildFromTemplate([
      { label: "Abrir Pocket PC Admin", click: showWindow },
      { type: "separator" },
      {
        label: "Salir",
        click: () => {
          app.isQuitting = true;
          app.quit();
        },
      },
    ]),
  );
  tray.on("click", showWindow);
}
function restartAgentWithPrevious(previous) {
  if (!previous) return;
  fetch("http://127.0.0.1:" + previous.port + "/system/restart", {
    method: "POST",
    headers: { "X-Token": previous.token },
    redirect: "error",
    signal: AbortSignal.timeout(2000),
  }).catch(() => {});
}
function needsAgentUpdate() {
  const installed = path.join(agentDirectory(), "PocketPCAgent.exe");
  if (!fs.existsSync(installed)) return true;
  const bundled = bundledAgentPath();
  if (fs.statSync(installed).size !== fs.statSync(bundled).size) return true;
  const hash = file => require("node:crypto").createHash("sha256").update(fs.readFileSync(file)).digest("hex");
  return hash(installed) !== hash(bundled);
}

async function launchAgent() {
  if (agentLaunchPromise) return agentLaunchPromise;
  agentLaunchPromise = (async () => {
    const dir = agentDirectory();
    const file = path.join(dir, "config.json");
    const src = bundledAgentPath();
    const exe = path.join(dir, "PocketPCAgent.exe");

    // If an agent is already answering at the configured path, reuse it immediately.
    if (fs.existsSync(file)) {
      try {
        const local = config(file);
        if (await pingCredentials(local)) {
          credentials = local;
          fs.writeFileSync(path.join(app.getPath("userData"), "agent-path"), file);
          connect();
          return true;
        }
      } catch {}
    }

    if (!agent) {
      fs.mkdirSync(dir, { recursive: true });
      if (needsAgentUpdate()) {
        try {
          fs.copyFileSync(src, exe);
        } catch {
          throw Error("No se pudo actualizar el agente. Sal de Pocket PC desde la bandeja y vuelve a iniciar la aplicación.");
        }
      }
      agent = require("node:child_process").spawn(exe, [], {
        cwd: dir,
        windowsHide: true,
        detached: true,
        stdio: "ignore",
      });
      agent.once("exit", () => {
        agent = undefined;
      });
      agent.once("error", () => {
        agent = undefined;
      });
      agent.unref();
    }
    const deadline = Date.now() + 30000;
    while (Date.now() < deadline) {
      await new Promise((resolve) => setTimeout(resolve, 250));
      if (!fs.existsSync(file)) {
        if (!agent) break;
        continue;
      }
      try {
        const local = config(file);
        if (!(await pingCredentials(local))) {
          if (!agent) break;
          continue;
        }
        credentials = local;
        fs.writeFileSync(path.join(app.getPath("userData"), "agent-path"), file);
        connect();
        return true;
      } catch {
        if (!agent) break;
      }
    }
    throw Error(
      "No se pudo iniciar el agente. Si ya está abierto, selecciona su config.json.",
    );
  })();
  try {
    return await agentLaunchPromise;
  } finally {
    agentLaunchPromise = undefined;
  }
}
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
let view = "presence";
function sendView() {
  if (socket?.readyState === WebSocket.OPEN)
    socket.send(JSON.stringify({ type: "view", view }));
}
function connect() {
  clearTimeout(retry);
  socket?.terminate();
  if (!credentials) return;
  const ws = (socket = new WebSocket(
    "ws://127.0.0.1:" + credentials.port + "/ws/stats",
    {
      headers: { "X-Token": credentials.token, "X-PocketPC-Client": "desktop" },
      handshakeTimeout: 15000,
    },
  ));
  ws.on("error", () => ws.terminate());
  ws.on("open", () => {
    if (ws !== socket || win.isDestroyed()) return;
    sendView();
    win.webContents.send("stats", { online: true });
  });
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
  aiWeather: ["POST", "/ai/weather"],
  aiCommand: ["POST", "/ai/command"],
  aiAudio: ["POST", "/ai/transcribe"],
  aiSpeech: ["POST", "/ai/transcribe?speech_command=true"],
  aiImage: ["POST", "/ai/describe"],
  settings: ["GET", "/settings"],
  save: ["PUT", "/settings"],
  network: ["GET", "/system/network"],
  ping: ["GET", "/system/ping"],
  qr: ["GET", "/system/pairing-qr"],
  scripts: ["POST", "/system/open-scripts"],
  listScripts: ["GET", "/system/scripts"],
  logs: ["GET", "/system/logs"],
  restart: ["POST", "/system/restart"],
  upload: ["POST", "/settings/background"],
  remove: ["DELETE", "/settings/background"],
  apps: ["GET", "/apps"],
  editShortcut: ["GET", "/apps"],
  programs: ["GET", "/programs"],
  powershell: ["POST", "/console/powershell"],
  processes: ["GET", "/processes"],
  add: ["POST", "/apps"],
  discord: ["GET", "/integrations/discord"],
  steam: ["GET", "/integrations/steam"],
  steamDeals: ["GET", "/integrations/steam/deals"],
  steamFriends: ["GET", "/integrations/steam/friends"],
  steamLaunch: ["POST", "/action/steam/launch"],
  openLink: ["POST", "/action/open-link"],
  obs: ["GET", "/integrations/obs"],
  obsAction: ["POST", "/integrations/obs/action"],
  mediaAction: ["POST", "/action/media"],
};
ipcMain.handle("request", async (e, key, value) => {
  if (e.senderFrame !== win.webContents.mainFrame)
    throw Error("Origen desconocido");
  if (key === "view") {
    if (!["idle", "presence", "stats", "media", "full"].includes(value))
      throw Error("Vista no válida");
    view = value;
    sendView();
    return;
  }
  if (key === "settings" || key === "security") await startup.promise;
  if (key === "bundled") return hasBundledAgent();
  if (key === "launch" && app.isPackaged) return launchAgent();
  if (key === "retry") {
    await startup.promise;
    loadCredentials();
    if (hasBundledAgent() && !(await pingCredentials(credentials))) return launchAgent();
    connect();
    return true;
  }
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
  if (key === "prefs") return readPreferences();
  if (key === "setPref") return writePreferences(value);
  if (key === "appVersion") return app.getVersion();
  if (key === "clearCache") {
    await session.defaultSession.clearCache();
    return true;
  }
  if (key === "openConfigFolder") {
    const file = activeConfigPath();
    if (file) shell.showItemInFolder(file);
    else await shell.openPath(agentDirectory());
    return true;
  }
  if (key === "exportConfig") {
    const file = activeConfigPath();
    if (!file) throw Error("No se encontró el config.json del agente");
    const result = await dialog.showSaveDialog(win, {
      title: "Exportar configuración",
      defaultPath: "pocketpc-config.json",
      filters: [{ name: "config.json", extensions: ["json"] }],
    });
    if (result.canceled || !result.filePath) return false;
    fs.copyFileSync(file, result.filePath);
    return true;
  }
  if (key === "importConfig") {
    const result = await dialog.showOpenDialog(win, {
      filters: [{ name: "config.json", extensions: ["json"] }],
      properties: ["openFile"],
    });
    if (result.canceled) return false;
    const incoming = config(result.filePaths[0]);
    const target = activeConfigPath();
    if (!target) throw Error("No se encontró el config.json del agente");
    fs.copyFileSync(result.filePaths[0], target);
    credentials = incoming;
    fs.writeFileSync(app.getPath("userData") + "/agent-path", target);
    connect();
    return true;
  }
  if (key === "security") {
    if (!credentials) return null;
    return {
      token: credentials.token,
      port: credentials.port,
      configPath: activeConfigPath(),
    };
  }
  if (key === "updateConfig") {
    const file = activeConfigPath();
    if (!file) throw Error("No se encontró el config.json del agente");
    const current = JSON.parse(fs.readFileSync(file, "utf8"));
    if (value && typeof value.token === "string") current.token = value.token;
    if (value && value.port !== undefined) current.port = Number(value.port);
    if (typeof current.token !== "string" || current.token.length < 32)
      throw Error("El token debe tener al menos 32 caracteres");
    if (
      !Number.isInteger(current.port) ||
      current.port < 1 ||
      current.port > 65535
    )
      throw Error("El puerto debe estar entre 1 y 65535");
    const previous = credentials ? { ...credentials } : null;
    fs.writeFileSync(file, JSON.stringify(current, null, 2) + "\n");
    credentials = { token: current.token, port: current.port };
    restartAgentWithPrevious(previous);
    setTimeout(connect, 1500);
    return { token: credentials.token, port: credentials.port };
  }
  if (key === "factoryReset") {
    if (credentials) {
      try {
        await fetch(
          "http://127.0.0.1:" + credentials.port + "/system/reset-settings",
          {
            method: "POST",
            headers: { "X-Token": credentials.token },
            redirect: "error",
            signal: AbortSignal.timeout(6000),
          },
        );
      } catch {}
    }
    fs.rmSync(preferencesPath(), { force: true });
    return readPreferences();
  }
  if (key === "musicApp") {
    if (value === "spotify") return shell.openExternal("spotify:");
    if (value === "youtube") return shell.openExternal("https://music.youtube.com/");
    throw Error("Aplicación desconocida");
  }
  if (key === "steamStore") {
    if (!/^[1-9][0-9]{0,11}$/.test(String(value))) throw Error("Juego inválido");
    return shell.openExternal("https://store.steampowered.com/app/" + value + "/");
  }
  if (key === "pageLayout") return pageLayout(activeConfigPath(),value);
  if (key === "browse") {
    const result = await dialog.showOpenDialog(win, {
      title: "Seleccionar programa",
      properties: ["openFile"],
      filters: [
        { name: "Programas", extensions: ["exe", "bat", "cmd", "lnk", "py", "ps1"] },
        { name: "Todos los archivos", extensions: ["*"] },
      ],
    });
    return result.canceled ? "" : result.filePaths[0];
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
      : key === "removeApp"
        ? ["DELETE", "/apps/" + value]
        : key === "openApp"
          ? ["POST", "/action/open"]
          : routes[key];
  const headers = { "X-Token": credentials.token };
  let body;
  if (["upload", "aiAudio", "aiSpeech", "aiImage"].includes(key)) {
    body = new FormData();
    body.append("file", new Blob([value.bytes]), value.name);
  } else if (["save", "add", "aiWeather", "aiCommand"].includes(key)) {
    headers["Content-Type"] = "application/json";
    body = JSON.stringify(value);
  } else if (key === "powershell") {
    const command = String(value ?? "").trim();
    if (!command || command.length > 4096) throw Error("Comando vacío o demasiado largo.");
    if (/remove-item|\brm\s+-[rf]|format-|stop-computer|restart-computer/i.test(command)) {
      const choice = await dialog.showMessageBox(win, {
        type:"warning", buttons:["Cancelar","Ejecutar"], defaultId:0, cancelId:0,
        message:"¿Ejecutar este comando potencialmente destructivo?", detail:command,
      });
      if (choice.response !== 1) return {output:"Comando cancelado."};
    }
    headers["Content-Type"] = "application/json";
    body = JSON.stringify({command});
  } else if (key === "openApp") {
    headers["Content-Type"] = "application/json";
    body = JSON.stringify({ app: value });
  } else if (key === "steamLaunch") {
    headers["Content-Type"] = "application/json";
    body = JSON.stringify({ appid: value });
  } else if (key === "openLink") {
    headers["Content-Type"] = "application/json";
    body = JSON.stringify({ target: value });
  } else if (key === "obsAction") {
    headers["Content-Type"] = "application/json";
    body = JSON.stringify(value);
  } else if (key === "mediaAction") {
    headers["Content-Type"] = "application/json";
    body = JSON.stringify({ action: value });
  }
  const response = await fetch("http://127.0.0.1:" + credentials.port + route, {
    method,
    headers,
    body,
    redirect: "error",
    signal: AbortSignal.timeout(
      key.startsWith("ai") ? 600000 : ["upload","media","programs","powershell"].includes(key)
        ? 60000
        : key === "obs" || key === "obsAction"
          ? 15000
          : 15000,
    ),
  });
  if (key === "powershell" && [404,405].includes(response.status))
    throw Error("La versión conectada del agente todavía no ofrece la consola PowerShell.");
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
  if (key === "editShortcut") return editShortcut(activeConfigPath(),await response.json(),value);
  if (key === "powershell" && !response.headers.get("content-type")?.includes("json"))
    return {output: await response.text()};
  return response.status === 204 ? null : response.json();
});
function loadCredentials() {
  credentials = undefined;
  const saved = app.getPath("userData") + "/agent-path";
  const base = app.isPackaged
    ? path.dirname(process.execPath)
    : app.getAppPath();
  for (const file of [
    fs.existsSync(saved) && fs.readFileSync(saved, "utf8"),
    path.join(agentDirectory(), "config.json"),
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
}
const gotLock = app.requestSingleInstanceLock();
if (!gotLock) {
  app.quit();
} else {
  app.on("second-instance", () => showWindow());
  app.whenReady().then(async () => {
    if (process.platform === "win32") {
      app.setAppUserModelId("com.jhoanrr18.pocketpc.admin");
    }
    loadCredentials();
    const preferences = readPreferences();
    win = new BrowserWindow({
      width: 1220,
      height: 820,
      minWidth: 800,
      minHeight: 620,
      show: false,
      icon: fs.existsSync(APP_ICON_PATH) ? APP_ICON_PATH : undefined,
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
    win.on("close", (e) => {
      if (app.isQuitting) return;
      if (readPreferences().closeToTray) {
        e.preventDefault();
        win.hide();
      }
    });
    await win.loadFile(path.join(__dirname, "../dist/index.html"));
    if (!preferences.startMinimized) win.show();
    createTray();
    try {
      if (await pingCredentials(credentials)) {
        connect();
        if (hasBundledAgent() && activeConfigPath() === path.join(agentDirectory(), "config.json") && needsAgentUpdate()) {
          dialog.showMessageBox(win, {
            type: "info",
            message: "Hay una actualización del agente de Pocket PC",
            detail: "El agente anterior sigue en ejecución. Cierra el administrador y el agente desde la bandeja de Windows y vuelve a abrir Pocket PC para aplicar la actualización."
          });
        }
      } else if (hasBundledAgent()) {
        await launchAgent().catch(() => connect());
      } else {
        connect();
      }
    } finally {
      startup.resolve();
    }
  });
}
app.on("window-all-closed", () => app.quit());
