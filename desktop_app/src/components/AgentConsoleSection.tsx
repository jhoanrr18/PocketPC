import { useEffect, useState } from "react";
import {
  Activity,
  Check,
  Copy,
  FileCode,
  FolderCode,
  FolderOpen,
  Network,
  Power,
  RefreshCw,
  ScrollText,
  Server,
  ShieldCheck,
  Wifi,
} from "lucide-react";
import { request, type Stats } from "../api/client";

type LogEntry = {
  time: string;
  level: string;
  logger: string;
  message: string;
};

type ScriptFile = { name: string; path: string };

function StatusCard({
  icon,
  label,
  value,
  hint,
  state,
  children,
}: {
  icon: React.ReactNode;
  label: string;
  value: string;
  hint?: string;
  state?: "ok" | "off" | "warn";
  children?: React.ReactNode;
}) {
  return (
    <div className={"status-card " + (state ?? "")}>
      <div className="status-head">
        <span className="card-icon">{icon}</span>
        <span className="status-label">{label}</span>
      </div>
      <strong className="status-value">{value}</strong>
      {hint && <small className="status-hint">{hint}</small>}
      {children}
    </div>
  );
}

export function AgentConsoleSection({
  stats,
  net,
  ping,
  status,
  onRefreshNetwork,
}: {
  stats: Stats | null;
  net: Record<string, string>;
  ping?: number;
  status: string;
  onRefreshNetwork: () => void;
}) {
  const [logs, setLogs] = useState<LogEntry[]>([]);
  const [logsError, setLogsError] = useState<string | null>(null);
  const [open, setOpen] = useState(false);
  const [copied, setCopied] = useState(false);
  const [probing, setProbing] = useState(false);
  const [probe, setProbe] = useState("");
  const [restarting, setRestarting] = useState(false);
  const [scripts, setScripts] = useState<ScriptFile[]>([]);
  const [scriptsError, setScriptsError] = useState<string | null>(null);
  const [scriptsBusy, setScriptsBusy] = useState(false);

  const online = !!stats;
  const port = net.port ?? "8000";
  const ip = net.local_ipv4 ?? "—";
  const address = ip !== "—" ? ip + ":" + port : "—";

  async function loadLogs() {
    try {
      const result = (await request("logs")) as { items: LogEntry[] };
      setLogs(Array.isArray(result?.items) ? result.items.slice(-60) : []);
      setLogsError(null);
    } catch {
      setLogsError("No se pudieron leer los registros del agente.");
    }
  }

  useEffect(() => {
    loadLogs();
    const id = setInterval(() => {
      if (!document.hidden) void loadLogs();
    }, 4000);
    return () => clearInterval(id);
  }, []);

  async function copyAddress() {
    try {
      await navigator.clipboard.writeText(address);
      setCopied(true);
      setTimeout(() => setCopied(false), 1600);
    } catch {
      setProbe("No se pudo copiar al portapapeles.");
    }
  }

  async function probeConnection() {
    setProbing(true);
    setProbe("");
    const start = performance.now();
    try {
      await request("ping");
      setProbe(
        "Conexión correcta · " + Math.round(performance.now() - start) + " ms",
      );
    } catch {
      setProbe("El agente no respondió. Revisa que esté abierto.");
    } finally {
      setProbing(false);
    }
  }

  async function restartAgent() {
    setRestarting(true);
    try {
      await request("restart");
      setProbe("Reiniciando el agente… espera unos segundos.");
    } catch {
      setProbe("No se pudo reiniciar el agente.");
    } finally {
      setTimeout(() => setRestarting(false), 3000);
    }
  }

  const tailscaleValue = net.tailscale_ipv4 || "Sin detectar";

  async function loadScripts() {
    setScriptsBusy(true);
    try {
      const result = (await request("listScripts")) as { items: ScriptFile[] };
      setScripts(Array.isArray(result?.items) ? result.items : []);
      setScriptsError(null);
    } catch {
      setScriptsError("No se pudieron leer los scripts del agente.");
    } finally {
      setScriptsBusy(false);
    }
  }

  async function openScriptsFolder() {
    try {
      await request("scripts");
      setScriptsError(null);
    } catch {
      setScriptsError("No se pudo abrir la carpeta pc_agent/scripts.");
    }
  }

  useEffect(() => {
    loadScripts();
  }, []);

  return (
    <>
      <article className="agent-hero">
        <h2>Consola del agente local</h2>
        <p className="hint">
          El agente local es el puente que conecta tu PC con el teléfono a
          través de tu red Wi-Fi.
        </p>
      </article>

      <PowerShellPanel />
      <div className="status-grid">
        <StatusCard
          icon={<Server size={19} />}
          label="Estado del agente"
          value={online ? "En línea" : "Desconectado"}
          state={online ? "ok" : "off"}
          hint={
            online
              ? "El escritorio está recibiendo métricas en vivo."
              : "Inicia PocketPCAgent.exe o pulsa Reintentar."
          }
        />
        <StatusCard
          icon={<Wifi size={19} />}
          label="Dirección local"
          value={address}
          state={ip !== "—" ? "ok" : "warn"}
          hint="Usa esta dirección y tu token para vincular el teléfono."
        >
          <button
            className="status-copy"
            onClick={copyAddress}
            disabled={ip === "—"}
          >
            {copied ? <Check size={15} /> : <Copy size={15} />}
            {copied ? "Copiada" : "Copiar dirección"}
          </button>
        </StatusCard>
        <StatusCard
          icon={<ShieldCheck size={19} />}
          label="Tailscale"
          value={net.tailscale_ipv4 ? "Activo" : "Inactivo"}
          state={net.tailscale_ipv4 ? "ok" : "off"}
          hint={
            net.tailscale_ipv4
              ? "Enlace privado: " + tailscaleValue
              : "Instala Tailscale para controlar tu PC desde otra red."
          }
        />
        <StatusCard
          icon={<Activity size={19} />}
          label="Teléfonos conectados"
          value={String(stats?.phones ?? "—")}
          hint={
            ping !== undefined
              ? "Latencia actual: " + ping + " ms"
              : "Latencia no disponible."
          }
        />
      </div>

      <article>
        <h2>Acciones rápidas</h2>
        <div className="quick-actions">
          <button onClick={onRefreshNetwork}>
            <Network size={16} /> Actualizar red
          </button>
          <button onClick={probeConnection} disabled={!online || probing}>
            <RefreshCw size={16} className={probing ? "spin" : ""} />
            {probing ? "Probando…" : "Probar conexión"}
          </button>
          <button
            className="danger"
            onClick={restartAgent}
            disabled={!online || restarting}
          >
            <Power size={16} /> Reiniciar agente
          </button>
        </div>
        {(probe || status) && (
          <p className="hint action-feedback">{probe || status}</p>
        )}
      </article>

      <article>
        <h2>
          <ScrollText size={17} /> Registros del agente
        </h2>
        <p className="hint">
          Últimos eventos reportados por el agente local en esta sesión.
        </p>
        <div className="row">
          <button onClick={() => setOpen((value) => !value)}>
            {open ? "Ocultar registros" : "Abrir consola de registros"}
          </button>
          <button onClick={loadLogs}>
            <RefreshCw size={15} /> Actualizar
          </button>
        </div>
        {open && (
          <div className="log-panel">
            {logsError ? (
              <p className="warn-line">{logsError}</p>
            ) : logs.length ? (
              logs.map((entry, index) => (
                <div className="log-line" key={index}>
                  <span className="log-time">{entry.time}</span>
                  <span className={"log-level " + entry.level.toLowerCase()}>
                    {entry.level}
                  </span>
                  <span className="log-message">{entry.message}</span>
                </div>
              ))
            ) : (
              <p className="empty">Todavía no hay eventos registrados.</p>
            )}
          </div>
        )}
      </article>

      <article>
        <h2>
          <FolderCode size={17} /> Scripts locales
        </h2>
        <p className="hint">
          Automatizaciones guardadas en <code>pc_agent/scripts</code>: archivos
          .py, .ps1 y .bat que el agente puede ejecutar.
        </p>
        <div className="row">
          <button onClick={openScriptsFolder}>
            <FolderOpen size={15} /> Abrir en el Explorador
          </button>
          <button onClick={loadScripts} disabled={scriptsBusy}>
            <RefreshCw size={15} className={scriptsBusy ? "spin" : ""} />
            {scriptsBusy ? "Recargando…" : "Recargar scripts"}
          </button>
        </div>
        {scriptsError ? (
          <p className="warn-line">{scriptsError}</p>
        ) : scripts.length ? (
          <div className="script-list">
            {scripts.map((script) => (
              <div className="script-row" key={script.path}>
                <FileCode size={15} />
                <span title={script.path}>{script.name}</span>
              </div>
            ))}
          </div>
        ) : (
          <p className="empty">No hay scripts en pc_agent/scripts todavía.</p>
        )}
      </article>
    </>
  );
}

function PowerShellPanel() {
  const [command, setCommand] = useState("");
  const [output, setOutput] = useState("");
  const [busy, setBusy] = useState(false);
  async function run() {
    const text = command.trim();
    if (!text || busy) return;
    setBusy(true);
    let result = "";
    try {
      const r = await request("powershell", text);
      result =
        typeof r === "string"
          ? r
          : [r?.output ?? r?.stdout, r?.stderr, r?.error]
              .filter(Boolean)
              .join("\n") || "Sin salida.";
      setCommand("");
    } catch (e) {
      result =
        String(e).split("Error: ").pop() || "No se pudo ejecutar la orden.";
    } finally {
      setBusy(false);
      setOutput((old) =>
        (old + "\nPS> " + text + "\n" + result + "\n").slice(-65536),
      );
    }
  }
  return (
    <article>
      <details>
        <summary>Consola PowerShell</summary>
        <pre
          className="command-output"
          role="log"
          ref={(node) => {
            if (node) node.scrollTop = node.scrollHeight;
          }}
        >
          {output || "PS>"}
        </pre>
        <form
          className="command-line"
          onSubmit={(e) => {
            e.preventDefault();
            void run();
          }}
        >
          <input
            aria-label="Comando PowerShell"
            placeholder="Escribe un comando"
            maxLength={4096}
            value={command}
            onChange={(e) => setCommand(e.target.value)}
            disabled={busy}
          />
          <button
            type="submit"
            className="primary"
            disabled={busy || !command.trim()}
          >
            {busy ? "Ejecutando…" : "Ejecutar"}
          </button>
          <button type="button" disabled={busy} onClick={() => setOutput("")}>
            Limpiar
          </button>
        </form>
      </details>
    </article>
  );
}
