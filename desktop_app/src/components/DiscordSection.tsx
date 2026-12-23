import { useEffect, useState } from "react";
import { ExternalLink, Link2, RefreshCw, ShieldQuestion } from "lucide-react";
import { request, type Settings } from "../api/client";
import { AppShortcutField } from "./AppShortcutField";
import type { Shortcut } from "./ShortcutsSection";

type DiscordStatus = {
  running: boolean;
  client_configured: boolean;
  user: {
    id?: string;
    name?: string;
    handle?: string;
    avatar_url?: string | null;
  } | null;
};

const lockedData = [
  ["Lista de amigos", "La API de Discord solo la entrega vinculando tu cuenta (OAuth2)."],
  ["Servidores", "Requiere autorización de tu cuenta con permisos de gremios."],
  ["Enviar mensajes", "Necesita OAuth2 con los permisos de mensajes del bot."],
];

export function DiscordSection({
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
  const [status, setStatus] = useState<DiscordStatus | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  async function refresh() {
    setBusy(true);
    try {
      setStatus((await request("discord")) as DiscordStatus);
      setError(null);
    } catch {
      setError("No se pudo consultar el estado de Discord.");
    } finally {
      setBusy(false);
    }
  }

  useEffect(() => {
    refresh();
    const id = setInterval(() => { if (!document.hidden) void refresh(); }, 6000);
    return () => clearInterval(id);
  }, []);

  async function openDiscord() {
    try {
      await request("openLink", "discord");
    } catch {
      setError("No se pudo abrir Discord. Comprueba que esté instalado.");
    }
  }

  const running = status?.running ?? false;
  const user = status?.user ?? null;

  return (
    <>
      <article className="integration-card">
        <div className="integration-head">
          <span className={"integration-dot " + (running ? "on" : "off")} />
          <h2>Discord</h2>
          <span className={"badge " + (running ? "badge-on" : "badge-off")}>
            {running ? "Conectado" : "No detectado"}
          </span>
        </div>
        <p className="hint">
          {running
            ? "Discord está abierto en este PC."
            : "Discord no está en ejecución. Ábrelo para ver tu estado en vivo."}
        </p>

        {user ? (
          <div className="account-row">
            {user.avatar_url ? (
              <img className="account-avatar" src={user.avatar_url} alt="" />
            ) : (
              <span className="account-avatar placeholder">
                {(user.name ?? "?").slice(0, 1).toUpperCase()}
              </span>
            )}
            <div>
              <strong>{user.name}</strong>
              {user.handle && <small>@{user.handle}</small>}
            </div>
          </div>
        ) : (
          <p className="empty">
            <ShieldQuestion size={16} /> Aún no se muestra tu usuario.
          </p>
        )}

        <div className="quick-actions">
          <button className="primary" onClick={refresh} disabled={busy}>
            <RefreshCw size={16} className={busy ? "spin" : ""} />
            {busy ? "Consultando…" : "Conectar con Discord"}
          </button>
          <button onClick={openDiscord}>
            <ExternalLink size={16} /> Abrir Discord
          </button>
        </div>
        {error && <p className="warn-line">{error}</p>}
      </article>

      <article>
        <h2>
          <Link2 size={17} /> Vincular tu cuenta
        </h2>
        <p className="hint">
          Para mostrar tu nombre y avatar usamos Discord RPC local: pega el
          Client ID de una aplicación de Discord (Developer Portal). No
          necesitas contraseñas.
        </p>
        <label className="form-field">
          Client ID de Discord
          <input
            value={integrations.discordClientId}
            onChange={(e) => onSave("discordClientId", e.target.value)}
            placeholder="Ej. 123456789012345678"
          />
        </label>
        {status?.client_configured && running && !user && (
          <p className="hint action-feedback">
            Client ID guardado. Asegúrate de que Discord esté abierto para leer
            tu perfil.
          </p>
        )}
        <div className="locked-list">
          {lockedData.map(([title, description]) => (
            <div className="locked-item" key={title}>
              <strong>{title}</strong>
              <small>{description}</small>
            </div>
          ))}
        </div>
      </article>

      <AppShortcutField
        title="Discord"
        defaultName="Discord"
        match="discord"
        apps={apps}
        onAdd={onAdd}
        onDelete={onDelete}
        onRun={onRun}
        onBrowse={onBrowse}
      />
    </>
  );
}
