import { useEffect, useState } from "react";
import {
  ExternalLink,
  Gamepad2,
  Play,
  RefreshCw,
  Tag,
  Users,
} from "lucide-react";
import { request, type Settings } from "../api/client";
import { AppShortcutField } from "./AppShortcutField";
import type { Shortcut } from "./ShortcutsSection";

type SteamStatus = {
  running: boolean;
  install_path: string | null;
  games: { appid: string; name: string }[];
  games_count: number;
};

type Deal = {
  appid?: string | number;
  id?: number;
  name?: string;
  discount?: number;
  final?: number;
  original?: number;
  currency?: string;
};

type Friend = {
  id: string;
  name?: string;
  avatar?: string;
  online?: boolean;
  game?: string;
};

function price(cents?: number, currency?: string) {
  if (cents === undefined || cents === null) return "—";
  if (cents === 0) return "Gratis";
  const value = (cents / 100).toFixed(2);
  return currency ? `${value} ${currency}` : value;
}

export function SteamSection({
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
  const [status, setStatus] = useState<SteamStatus | null>(null);
  const [deals, setDeals] = useState<Deal[]>([]);
  const [friends, setFriends] = useState<Friend[]>([]);
  const [friendsConfigured, setFriendsConfigured] = useState(false);
  const [linking, setLinking] = useState(false);
  const [busy, setBusy] = useState(false);
  const [dealsBusy, setDealsBusy] = useState(false);
  const [message, setMessage] = useState("");

  async function loadStatus() {
    setBusy(true);
    try {
      setStatus((await request("steam")) as SteamStatus);
    } catch {
      setMessage("No se pudo consultar Steam.");
    } finally {
      setBusy(false);
    }
  }

  async function loadDeals() {
    setDealsBusy(true);
    try {
      const result = (await request("steamDeals")) as { items: Deal[] };
      setDeals(Array.isArray(result?.items) ? result.items : []);
    } catch {
      setMessage("No se pudieron cargar las ofertas de Steam.");
    } finally {
      setDealsBusy(false);
    }
  }

  async function loadFriends() {
    try {
      const result = (await request("steamFriends")) as {
        configured: boolean;
        friends: Friend[];
      };
      setFriendsConfigured(result?.configured ?? false);
      setFriends(Array.isArray(result?.friends) ? result.friends : []);
    } catch {
      setFriendsConfigured(false);
    }
  }

  useEffect(() => {
    loadStatus();
    loadDeals();
    if (integrations.steamApiKey && integrations.steamId) void loadFriends();
  }, []);

  async function launch(appid: string, name: string) {
    try {
      await request("steamLaunch", appid);
      setMessage("Abriendo " + name + "…");
    } catch {
      setMessage("No se pudo abrir " + name + ".");
    }
  }

  async function openSteam() {
    try {
      await request("openLink", "steam");
    } catch {
      setMessage("No se pudo abrir Steam.");
    }
  }

  const running = status?.running ?? false;
  const games = status?.games ?? [];

  return (
    <>
      <article className="integration-card">
        <div className="integration-head">
          <span className={"integration-dot " + (running ? "on" : "off")} />
          <h2>Steam</h2>
          <span className={"badge " + (running ? "badge-on" : "badge-off")}>
            {running ? "Conectado" : "No detectado"}
          </span>
        </div>
        <p className="hint">
          {status
            ? `Biblioteca detectada · ${status.games_count} juegos instalados.`
            : "Detectando la biblioteca de Steam…"}
        </p>
        {status?.install_path && (
          <p className="path-note" title={status.install_path}>
            {status.install_path}
          </p>
        )}
        <div className="quick-actions">
          <button onClick={loadStatus} disabled={busy}>
            <RefreshCw size={16} className={busy ? "spin" : ""} /> Detectar
          </button>
          <button className="primary" onClick={openSteam}>
            <ExternalLink size={16} /> Abrir Steam
          </button>
        </div>
        {message && <p className="hint action-feedback">{message}</p>}
      </article>

      <article>
        <h2>
          <Gamepad2 size={17} /> Juegos instalados
        </h2>
        {games.length ? (
          <div className="game-list">
            {games.map((game) => (
              <div className="game-row" key={game.appid}>
                <GameThumbnail appid={game.appid} name={game.name} />
                <span className="game-name" title={game.name}>
                  {game.name}
                </span>
                <button
                  className="icon-btn"
                  title="Abrir juego desde Pocket PC"
                  onClick={() => launch(game.appid, game.name)}
                >
                  <Play size={16} />
                </button>
              </div>
            ))}
          </div>
        ) : (
          <p className="empty">No se encontraron juegos instalados.</p>
        )}
      </article>

      <article>
        <div className="integration-head">
          <span className="card-icon">
            <Tag size={17} />
          </span>
          <h2>Ofertas y descuentos</h2>
          <button onClick={loadDeals} disabled={dealsBusy}>
            <RefreshCw size={15} className={dealsBusy ? "spin" : ""} />
            Actualizar
          </button>
        </div>
        <p className="hint">
          Descuentos destacados de la tienda de Steam (API pública, sin clave).
        </p>
        {deals.length ? (
          <div className="deal-grid">
            {deals.map((deal) => (
              <a
                className="deal-card"
                key={deal.appid ?? deal.id ?? deal.name}
                href={`https://store.steampowered.com/app/${deal.appid ?? deal.id}/`}
                onClick={(e) => {
                  e.preventDefault();
                  void request("steamStore", deal.appid ?? deal.id).catch(() =>
                    setMessage("No se pudo abrir la tienda."),
                  );
                }}
              >
                <strong>{deal.name}</strong>
                <div className="deal-prices">
                  <span className="deal-discount">-{deal.discount ?? 0}%</span>
                  <span className="deal-final">
                    {price(deal.final, deal.currency)}
                  </span>
                  {deal.original !== undefined &&
                    deal.original !== deal.final && (
                      <span className="deal-original">
                        {price(deal.original, deal.currency)}
                      </span>
                    )}
                </div>
              </a>
            ))}
          </div>
        ) : (
          <p className="empty">
            {dealsBusy
              ? "Cargando ofertas…"
              : "Sin ofertas disponibles en este momento."}
          </p>
        )}
      </article>

      {!integrations.steamApiKey.trim() && !linking ? (
        <button className="link-steam" onClick={() => setLinking(true)}>
          Vincular Steam Web API (opcional)
        </button>
      ) : (
        <article>
          <h2>
            <Users size={17} /> Amigos en línea
          </h2>
          {friendsConfigured ? (
            friends.length ? (
              <div className="friend-list">
                {friends.map((friend) => (
                  <div className="friend-row" key={friend.id}>
                    {friend.avatar ? (
                      <img
                        className="account-avatar"
                        src={friend.avatar}
                        alt=""
                      />
                    ) : (
                      <span className="account-avatar placeholder">
                        {(friend.name ?? "?").slice(0, 1).toUpperCase()}
                      </span>
                    )}
                    <div className="friend-info">
                      <strong>{friend.name ?? friend.id}</strong>
                      {friend.game && <small>Jugando a {friend.game}</small>}
                    </div>
                    <span
                      className={
                        "badge " + (friend.online ? "badge-on" : "badge-off")
                      }
                    >
                      {friend.online ? "En línea" : "Ausente"}
                    </span>
                  </div>
                ))}
              </div>
            ) : (
              <p className="empty">No hay amigos para mostrar.</p>
            )
          ) : (
            <p className="hint">
              Para ver tus amigos en línea debes vincular tu SteamID y una Web
              API Key de Steam en la configuración avanzada de abajo.
            </p>
          )}
          <div className="form-grid">
            <label className="form-field">
              SteamID (64 bits)
              <input
                value={integrations.steamId}
                onChange={(e) => onSave("steamId", e.target.value)}
                placeholder="Ej. 76561197960287930"
              />
            </label>
            <label className="form-field">
              Steam Web API Key
              <input
                type="password"
                value={integrations.steamApiKey}
                onChange={(e) => onSave("steamApiKey", e.target.value)}
                placeholder="Clave de https://steamcommunity.com/dev/apikey"
              />
            </label>
            <button className="add-btn" onClick={loadFriends}>
              <RefreshCw size={16} /> Consultar amigos
            </button>
          </div>
          {!integrations.steamApiKey.trim() && (
            <button onClick={() => setLinking(false)}>Cerrar</button>
          )}
        </article>
      )}

      <AppShortcutField
        title="Steam"
        defaultName="Steam"
        match="steam"
        apps={apps}
        onAdd={onAdd}
        onDelete={onDelete}
        onRun={onRun}
        onBrowse={onBrowse}
      />
    </>
  );
}

function GameThumbnail({ appid, name }: { appid: string; name: string }) {
  const [failed, fail] = useState(false);
  if (failed || !/^\d+$/.test(appid))
    return (
      <span className="game-avatar">{name.slice(0, 1).toUpperCase()}</span>
    );
  return (
    <img
      loading="lazy"
      referrerPolicy="no-referrer"
      className="steam-cover"
      alt=""
      onError={() => fail(true)}
      src={`https://cdn.cloudflare.steamstatic.com/steam/apps/${appid}/header.jpg`}
    />
  );
}
