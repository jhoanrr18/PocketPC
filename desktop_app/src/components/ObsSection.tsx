import { useEffect, useState } from "react";
import {
  CircleDot,
  Mic,
  MicOff,
  MonitorPlay,
  Radio,
  RefreshCw,
  Video,
} from "lucide-react";
import { request, type Settings } from "../api/client";
import { AppShortcutField } from "./AppShortcutField";
import type { Shortcut } from "./ShortcutsSection";

type ObsStatus = {
  connected: boolean;
  detail?: string;
  streaming?: boolean;
  recording?: boolean;
  scene?: string;
  scenes?: string[];
};

export function ObsSection({
  apps,
  onAdd,
  onDelete,
  onRun,
  onBrowse,
  integrations,
  onSave,
}: {
  apps: Shortcut[];
  onAdd: (name: string, path: string) => Promise<void>;
  onDelete: (id: string) => Promise<void>;
  onRun: (id: string) => Promise<void>;
  onBrowse: () => Promise<string>;
  integrations: Settings["integrations"];
  onSave: (key: keyof Settings["integrations"], value: string | number) => void;
}) {
  const [status, setStatus] = useState<ObsStatus | null>(null);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState("");
  const [port, setPort] = useState(String(integrations.obsPort));
  const [password, setPassword] = useState(integrations.obsPassword);

  async function refresh() {
    setBusy(true);
    try {
      setStatus((await request("obs")) as ObsStatus);
    } catch {
      setStatus({ connected: false, detail: "No se pudo consultar OBS." });
    } finally {
      setBusy(false);
    }
  }

  useEffect(() => {
    refresh();
    const id = setInterval(() => { if (!document.hidden) void refresh(); }, 5000);
    return () => clearInterval(id);
  }, [integrations.obsPort, integrations.obsPassword]);

  async function connect() {
    const value = Number(port);
    if (!Number.isInteger(value) || value < 1 || value > 65535) {
      setMessage("El puerto debe ser un número entre 1 y 65535.");
      return;
    }
    onSave("obsPort", value);
    onSave("obsPassword", password);
    setMessage("Guardando y conectando…");
    await new Promise((resolve) => setTimeout(resolve, 450));
    await refresh();
    setMessage("");
  }

  async function run(action: string, value?: string) {
    setBusy(true);
    try {
      const result = (await request("obsAction", { action, value })) as {
        message?: string;
      };
      if (result?.message) setMessage(result.message);
      await refresh();
    } catch {
      setMessage("No se pudo ejecutar la acción en OBS.");
    } finally {
      setBusy(false);
    }
  }

  const connected = status?.connected ?? false;
  const streaming = status?.streaming ?? false;
  const recording = status?.recording ?? false;
  const stateLabel = streaming
    ? "Transmitiendo"
    : recording
      ? "Grabando"
      : "Inactivo";

  return (
    <>
      <article className="integration-card">
        <div className="integration-head">
          <span className={"integration-dot " + (connected ? "on" : "off")} />
          <h2>OBS Studio</h2>
          <span className={"badge " + (connected ? "badge-on" : "badge-off")}>
            {connected ? stateLabel : "Desconectado"}
          </span>
        </div>
        <p className="hint">
          Controla OBS desde el teléfono usando obs-websocket (incluido en OBS
          28+, puerto 4455).
        </p>
        <div className="form-grid">
          <label className="form-field">
            Puerto de OBS WebSocket
            <input
              type="number"
              min="1"
              max="65535"
              value={port}
              onChange={(e) => setPort(e.target.value)}
              placeholder="4455"
            />
          </label>
          <label className="form-field">
            Contraseña de OBS WebSocket (opcional)
            <input
              type="password"
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              placeholder="Déjala vacía si no la usas"
            />
          </label>
          <button className="primary add-btn" onClick={connect} disabled={busy}>
            <Radio size={16} /> {busy ? "Conectando…" : "Conectar con OBS"}
          </button>
        </div>
        {status && !connected && status.detail && (
          <p className="warn-line">{status.detail}</p>
        )}
        {message && <p className="hint action-feedback">{message}</p>}
      </article>

      {connected && (
        <article>
          <h2>
            <MonitorPlay size={17} /> Controles de emisión
          </h2>
          <div className="obs-grid">
            <button
              className={streaming ? "danger" : "primary"}
              onClick={() => run(streaming ? "stop_stream" : "start_stream")}
              disabled={busy}
            >
              <Radio size={16} />
              {streaming ? "Detener transmisión" : "Iniciar transmisión"}
            </button>
            <button
              className={recording ? "danger" : ""}
              onClick={() => run(recording ? "stop_record" : "start_record")}
              disabled={busy}
            >
              <CircleDot size={16} />
              {recording ? "Detener grabación" : "Iniciar grabación"}
            </button>
            <button onClick={() => run("toggle_mute")} disabled={busy}>
              <MicOff size={16} /> Silenciar / activar micrófono
            </button>
          </div>
          <div className="obs-state">
            <span className={streaming ? "on" : ""}>
              <Radio size={15} /> {streaming ? "Transmitiendo" : "Sin emisión"}
            </span>
            <span className={recording ? "on" : ""}>
              <Video size={15} /> {recording ? "Grabando" : "Sin grabación"}
            </span>
            <span>
              <Mic size={15} /> Micrófono disponible
            </span>
          </div>
        </article>
      )}

      {connected && (
        <article>
          <h2>Escenas</h2>
          <p className="hint">Activa una escena en el programa de OBS.</p>
          <div className="scene-grid">
            {(status?.scenes ?? []).map((scene) => (
              <button
                key={scene}
                className={"scene-tab" + (scene === status?.scene ? " is-active" : "")}
                onClick={() => run("set_scene", scene)}
                disabled={busy}
              >
                {scene}
              </button>
            ))}
            {!status?.scenes?.length && (
              <p className="empty">No se detectaron escenas en OBS.</p>
            )}
          </div>
          {status?.scene && (
            <button className="add-btn" onClick={refresh} disabled={busy}>
              <RefreshCw size={16} /> Actualizar escenas
            </button>
          )}
        </article>
      )}

      <AppShortcutField
        title="OBS Studio"
        defaultName="OBS Studio"
        match="obs"
        apps={apps}
        onAdd={onAdd}
        onDelete={onDelete}
        onRun={onRun}
        onBrowse={onBrowse}
      />
    </>
  );
}
