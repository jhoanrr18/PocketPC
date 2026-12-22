import { useState } from "react";
import {
  Check,
  Copy,
  QrCode,
  RefreshCw,
  ShieldCheck,
  Smartphone,
  Usb,
  Wifi,
} from "lucide-react";
import type { Stats } from "../api/client";

export function ConnectionSection({
  stats,
  net,
  onRefreshNetwork,
  onShowQR,
}: {
  stats: Stats | null;
  net: Record<string, string>;
  onRefreshNetwork: () => void;
  onShowQR: () => void;
}) {
  const [copied, setCopied] = useState(false);
  const ip = net.local_ipv4 || "—";
  const port = net.port ?? "8000";
  const address = ip === "—" ? "—" : `${ip}:${port}`;
  const tailscale = net.tailscale_ipv4;
  const phones = stats?.phones;

  async function copyAddress() {
    if (address === "—") return;
    try {
      await navigator.clipboard.writeText(address);
      setCopied(true);
      setTimeout(() => setCopied(false), 1600);
    } catch {
      setCopied(false);
    }
  }

  return (
    <>
      <article className="agent-hero">
        <div className="conn-counter">
          <span className="card-icon">
            <Smartphone size={20} />
          </span>
          <div className="conn-counter-text">
            <strong>Dispositivos conectados · {phones ?? "—"}</strong>
            <small>Celulares vinculados al agente en este momento.</small>
          </div>
          <button className="primary" onClick={onShowQR}>
            <QrCode size={16} /> Mostrar QR
          </button>
        </div>
      </article>

      <div className="conn-grid">
        <article className="conn-card">
          <div className="integration-head">
            <span className="card-icon">
              <Wifi size={18} />
            </span>
            <h2>Red local (Wi-Fi / LAN)</h2>
            <span className={"badge " + (stats ? "badge-on" : "badge-off")}>
              {stats ? "En línea" : "Sin conexión"}
            </span>
          </div>
          <p className="hint">
            El teléfono y el PC deben estar en la misma red Wi-Fi.
          </p>
          <div className="conn-rows">
            <span className="conn-key">IPv4 local</span>
            <span className="conn-val">{ip}</span>
            <span className="conn-key">Puerto</span>
            <span className="conn-val">{port}</span>
          </div>
          <div className="conn-actions">
            <button onClick={copyAddress}>
              {copied ? <Check size={15} /> : <Copy size={15} />}
              {copied ? "¡Copiada!" : "Copiar dirección"}
            </button>
            <button onClick={onShowQR}>
              <QrCode size={15} /> Mostrar QR
            </button>
          </div>
        </article>

        <article className="conn-card">
          <div className="integration-head">
            <span className="card-icon">
              <ShieldCheck size={18} />
            </span>
            <h2>Tailscale</h2>
            <span
              className={"badge " + (tailscale ? "badge-on" : "badge-off")}
            >
              {tailscale ? "Conectado" : "No detectado"}
            </span>
          </div>
          <p className="hint">
            Acceso remoto fuera de casa: la VPN crea una red privada entre tu PC
            y el teléfono aunque estén en redes distintas.
          </p>
          <div className="conn-rows">
            <span className="conn-key">IP de Tailscale</span>
            <span className="conn-val">{tailscale ?? "—"}</span>
          </div>
          <div className="conn-actions">
            <button onClick={onRefreshNetwork}>
              <RefreshCw size={15} /> Detectar / Actualizar
            </button>
          </div>
          <p className="path-note">tailscale.com/download</p>
        </article>

        <article className="conn-card">
          <div className="integration-head">
            <span className="card-icon">
              <Usb size={18} />
            </span>
            <h2>USB / Red compartida (Tethering)</h2>
          </div>
          <ol className="conn-guide">
            <li>
              Conecta el teléfono al PC con un cable USB y activa{" "}
              <strong>Anclaje a red por USB</strong> en Ajustes → Zona Wi-Fi.
            </li>
            <li>
              Como alternativa, activa el <strong>punto de acceso</strong> del
              teléfono y conecta el PC a esa red.
            </li>
            <li>
              Úsalo si el Wi-Fi del lugar bloquea conexiones entre dispositivos
              o estás en una red pública.
            </li>
            <li>
              Con el tethering, abre de nuevo la app móvil: la IP del PC suele
              cambiar a un rango tipo <code>192.168.42.x</code>.
            </li>
          </ol>
        </article>
      </div>
    </>
  );
}
