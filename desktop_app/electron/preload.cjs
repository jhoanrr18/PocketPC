const { contextBridge, ipcRenderer } = require("electron");
contextBridge.exposeInMainWorld("agent", {
  request: (...args) => ipcRenderer.invoke("request", ...args),
  listen: (callback) => {
    const listener = (_, value) => callback(value);
    ipcRenderer.on("stats", listener);
    return () => ipcRenderer.removeListener("stats", listener);
  },
});
