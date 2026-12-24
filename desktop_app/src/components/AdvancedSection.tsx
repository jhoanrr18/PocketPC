import { firewallCommand } from "../utils/connectionErrors";
import { useEffect, useState } from "react";
import {
  AlertTriangle,
  Clipboard,
  Database,
  Eraser,
  Eye,
  EyeOff,
  FileDown,
  FileUp,
  FolderOpen,
  KeyRound,
  Plug,
  RefreshCw,
  RotateCcw,
  ScrollText,
  ShieldCheck,
  Wrench,
} from "lucide-react";
import { request, type SecurityInfo } from "../api/client";

type LogEntry = {
  time: string;
  level: string;
  logger: string;
  message: string;
};

type Confirm = "token" | "factory";

function Card({
  icon,
  title,
  description,
  control,
  warn = false,
}: {
  icon: React.ReactNode;
  title: string;
  description?: string;
  control: React.ReactNode;
  warn?: boolean;
}) {
  return (
    <div className={"access-card" + (warn ? " is-warn" : "")}>
      <span className="card-icon">{icon}</span>
      <div className="access-body">
        <strong>{title}</strong>
        {description && <small>{description}</small>}
      </div>
      <div className="access-control">{control}</div>
    </div>
  );
}

function button(
  label: string,
  icon: React.ReactNode,
  onClick: () => void,
  disabled = false,
  danger = false,
) {
  return (
    <button
      className={danger ? "danger-btn" : ""}
      onClick={onClick}
      disabled={disabled}
    >
      {icon} {label}
    </button>
  );
}

export function AdvancedSection({
  security,
  onError,
  onSync,
  onReloadSecurity,
}: {
  security: SecurityInfo | null;
  onError: (error: unknown) => void;
  onSync: () => void;
  onReloadSecurity: () => void;
}) {
  const [tokenVisible, setTokenVisible] = useState(false);
  const [port, setPort] = useState(String(security?.port ?? 8000));
  const [confirm, setConfirm] = useState<Confirm | null>(null);
  const [busy, setBusy] = useState("");
  const [feedback, setFeedback] = useState("");
  const [logs, setLogs] = useState<LogEntry[] | null>(null);
  const [logsError, setLogsError] = useState<string | null>(null);

  const agentPort = security?.port ?? 8000;

  useEffect(() => {
    if (security) setPort(String(security.port));
  }, [security?.port]);

  const token = security?.token ?? "";
  const [copied, setCopied] = useState(false);
  useEffect(() => {
    setTokenVisible(false);
    setCopied(false);
  }, [token]);
  useEffect(() => {
    if (!copied) return;
    const timer = window.setTimeout(() => setCopied(false), 2200);
    return () => window.clearTimeout(timer);
  }, [copied]);

  const firewall = firewallCommand(agentPort);

  async function run(key: string, value: unknown, done: string) {
    setBusy(key);
    setFeedback("");
    try {
      await request(key, value);
      setFeedback(done);
    } catch (error) {
      onError(error);
    } finally {
      setBusy("");
    }
  }

  async function pickConfig() {
    setBusy("config");
    setFeedback("");
    try {
      const ok = await request("config");
      if (ok) {
        setFeedback("config.json cargado y agente reconectado.");
        onSync();
        onReloadSecurity();
      }
    } catch (error) {
      onError(error);
    } finally {
      setBusy("");
    }
  }

  async function importConfig() {
    setBusy("importConfig");
    setFeedback("");
    try {
      const ok = await request("importConfig");
      if (ok) {
        setFeedback("Configuración importada y aplicada.");
        onSync();
        onReloadSecurity();
      }
    } catch (error) {
      onError(error);
    } finally {
      setBusy("");
    }
  }

  async function copyFirewall() {
    try {
      await navigator.clipboard.writeText(firewall);
      setFeedback("Comando de Firewall copiado al portapapeles.");
    } catch {
      setFeedback("No se pudo copiar al portapapeles.");
    }
  }

  function randomToken() {
    const bytes = new Uint8Array(36);
    crypto.getRandomValues(bytes);
    return Array.from(bytes, (byte) => byte.toString(16).padStart(2, "0")).join(
      "",
    );
  }

  async function regenerateToken() {
    setConfirm(null);
    setBusy("token");
    setFeedback("");
    try {
      await request("updateConfig", { token: randomToken() });
      setFeedback(
        "Token regenerado. Los teléfonos deberán volver a vincularse con el QR.",
      );
      onReloadSecurity();
    } catch (error) {
      onError(error);
    } finally {
      setBusy("");
    }
  }

  async function applyPort() {
    const value = Number(port);
    if (!Number.isInteger(value) || value < 1 || value > 65535) {
      setFeedback("El puerto debe estar entre 1 y 65535.");
      return;
    }
    setBusy("port");
    setFeedback("");
    try {
      await request("updateConfig", { port: value });
      setFeedback("Puerto actualizado a " + value + ". El agente se reinició.");
      onReloadSecurity();
    } catch (error) {
      onError(error);
    } finally {
      setBusy("");
    }
  }

  async function loadLogs() {
    setBusy("logs");
    try {
      const result = (await request("logs")) as { items: LogEntry[] };
      setLogs(Array.isArray(result?.items) ? result.items.slice(-40) : []);
      setLogsError(null);
    } catch {
      setLogsError("No se pudieron leer los registros del agente.");
    } finally {
      setBusy("");
    }
  }

  async function factoryReset() {
    setConfirm(null);
    setBusy("factoryReset");
    setFeedback("");
    try {
      await request("factoryReset");
      setFeedback("Ajustes restablecidos de fábrica.");
      onSync();
      onReloadSecurity();
    } catch (error) {
      onError(error);
    } finally {
      setBusy("");
    }
  }

  return (
    <>
      <article className="agent-hero">
        <h2>Ajustes avanzados</h2>
        <p className="hint">
          Copias de seguridad, seguridad del token y herramientas de
          mantenimiento. Las opciones marcadas en amarillo afectan la conexión;
          úsalas con cuidado.
        </p>
      </article>

      <article>
        <h2>
          <Database size={17} /> Configuración y respaldo (config.json)
        </h2>
        <div className="access-grid">
          <Card
            icon={<Plug size={19} />}
            title="Elegir config.json"
            description="Carga el archivo de configuración de un agente ya abierto."
            control={button(
              "Elegir",
              <Plug size={15} />,
              pickConfig,
              busy === "config",
            )}
          />
          <Card
            icon={<RefreshCw size={19} />}
            title="Sincronizar ahora"
            description="Vuelve a leer los ajustes desde el agente local."
            control={button("Sincronizar", <RefreshCw size={15} />, onSync)}
          />
          <Card
            icon={<FileDown size={19} />}
            title="Exportar configuración"
            description="Guarda una copia de config.json donde elijas."
            control={button(
              "Exportar",
              <FileDown size={15} />,
              () => run("exportConfig", undefined, "Configuración exportada."),
              busy === "exportConfig",
            )}
          />
          <Card
            icon={<FileUp size={19} />}
            title="Importar configuración"
            description="Reemplaza config.json con un archivo de respaldo."
            control={button(
              "Importar",
              <FileUp size={15} />,
              importConfig,
              busy === "importConfig",
            )}
          />
          <Card
            icon={<FolderOpen size={19} />}
            title="Abrir carpeta de configuración"
            description="Abre en el Explorador la carpeta que contiene config.json."
            control={button(
              "Abrir carpeta",
              <FolderOpen size={15} />,
              () => run("openConfigFolder", undefined, ""),
              busy === "openConfigFolder",
            )}
          />
        </div>
        {security?.configPath && (
          <p className="path-note">{security.configPath}</p>
        )}
      </article>

      <article>
        <h2>
          <ShieldCheck size={17} /> Seguridad y Token
        </h2>
        <div className="access-grid">
          <Card
            warn
            icon={<KeyRound size={19} />}
            title="Token de acceso"
            description="Clave privada que vincula el teléfono con el agente."
            control={
              <div className="token-field">
                <span className="token-value">
                  {tokenVisible ? token || "—" : "••••••••••••"}
                </span>
                <button
                  className="token-toggle"
                  aria-label={tokenVisible ? "Ocultar token" : "Mostrar token"}
                  onClick={() => setTokenVisible((value) => !value)}
                >
                  {tokenVisible ? <EyeOff size={15} /> : <Eye size={15} />}
                  {tokenVisible ? "Ocultar" : "Mostrar"}
                </button>
                <button
                  disabled={!token}
                  onClick={async () => {
                    try {
                      await navigator.clipboard.writeText(token);
                      setCopied(true);
                    } catch {
                      setFeedback("No se pudo copiar el token.");
                    }
                  }}
                >
                  <Clipboard size={15} /> Copiar
                </button>
                {copied && (
                  <span role="status" className="copy-toast">
                    Copiado
                  </span>
                )}
                {button(
                  "Regenerar",
                  <RotateCcw size={15} />,
                  () => setConfirm("token"),
                  busy === "token",
                  true,
                )}
              </div>
            }
          />
          <Card
            warn
            icon={<Plug size={19} />}
            title="Puerto del agente"
            description="Puerto local del agente (por defecto 8000). El agente se reinicia al cambiarlo."
            control={
              <div className="port-field">
                <input
                  type="number"
                  min="1"
                  max="65535"
                  value={port}
                  aria-label="Puerto del agente"
                  onChange={(event) => setPort(event.target.value)}
                />
                <button onClick={applyPort} disabled={busy === "port"}>
                  Guardar
                </button>
              </div>
            }
          />
        </div>
        <p className="warn-line">
          <AlertTriangle size={14} /> Regenerar el token o cambiar el puerto
          reinicia el agente y obliga a revincular los teléfonos.
        </p>
      </article>

      <article>
        <h2>
          <Wrench size={17} /> Diagnóstico y mantenimiento
        </h2>
        <div className="access-grid">
          <Card
            icon={<ShieldCheck size={19} />}
            title="Permitir el agente en el Firewall"
            description={
              "Ejecuta el comando en PowerShell como administrador para permitir al agente incluido en la red local con cualquier perfil de Windows. Puerto " +
              agentPort +
              "."
            }
            control={button(
              "Copiar comando",
              <Clipboard size={15} />,
              copyFirewall,
            )}
          />
          <Card
            icon={<ScrollText size={19} />}
            title="Ver logs del agente"
            description="Últimos eventos reportados por el agente local."
            control={button(
              "Ver logs",
              <ScrollText size={15} />,
              loadLogs,
              busy === "logs",
            )}
          />
          <Card
            icon={<Eraser size={19} />}
            title="Limpiar caché de la app"
            description="Borra archivos temporales y recursos en caché del administrador."
            control={button(
              "Limpiar caché",
              <Eraser size={15} />,
              () => run("clearCache", undefined, "Caché limpiada."),
              busy === "clearCache",
            )}
          />
          <Card
            warn
            icon={<RotateCcw size={19} />}
            title="Restablecer ajustes de fábrica"
            description="Devuelve todos los ajustes del teléfono y de la app a sus valores iniciales."
            control={button(
              "Restablecer",
              <RotateCcw size={15} />,
              () => setConfirm("factory"),
              busy === "factoryReset",
              true,
            )}
          />
        </div>
        {(logs || logsError) && (
          <div className="log-panel">
            {logsError ? (
              <p className="warn-line">{logsError}</p>
            ) : logs && logs.length ? (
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

      <details className="soon">
        <summary>Próximamente / Experimental</summary>
        <h3>Webhooks</h3>
        <p>
          Esta versión del agente no admite webhooks. Se habilitará en una
          futura actualización para notificar eventos a otros servicios.
        </p>
      </details>

      {feedback && <p className="hint action-feedback">{feedback}</p>}

      {confirm && (
        <dialog
          ref={(node) => {
            if (node && !node.open) node.showModal();
          }}
          onClose={() => setConfirm(null)}
        >
          <h2>
            {confirm === "token"
              ? "Regenerar token"
              : "Restablecer ajustes de fábrica"}
          </h2>
          <p>
            {confirm === "token"
              ? "Se generará un token nuevo y el agente se reiniciará. Todos los teléfonos vinculados deberán escanear el QR otra vez. ¿Deseas continuar?"
              : "Se borrarán los ajustes del teléfono y las preferencias de esta app, volviendo a los valores iniciales. Esta acción no se puede deshacer. ¿Deseas continuar?"}
          </p>
          <div className="dialog-actions">
            <button onClick={() => setConfirm(null)}>Cancelar</button>
            <button
              className="danger-btn"
              onClick={confirm === "token" ? regenerateToken : factoryReset}
            >
              {confirm === "token" ? "Regenerar token" : "Restablecer"}
            </button>
          </div>
        </dialog>
      )}
    </>
  );
}
