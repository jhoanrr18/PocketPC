import { QrCode, Smartphone } from "lucide-react";
import logoUrl from "../assets/logo.png";

function pingLevel(ping?: number) {
  if (ping === undefined) return "";
  if (ping < 50) return "ok";
  if (ping <= 120) return "warn";
  return "bad";
}

export function TopBar({
  version,
  phones,
  qr,
  connected,
  ping,
  showPing,
  onTogglePing,
}: {
  version: string;
  phones?: number;
  qr: () => void;
  connected: boolean;
  ping?: number;
  showPing?: boolean;
  onTogglePing?: (next: boolean) => void;
}) {
  return (
    <header>
      <img className="brand-logo" src={logoUrl} alt="Pocket PC" />
      <strong>Pocket PC</strong>
      <span>v{version}</span>
      <div className={"pill ml-auto " + (phones ? "live" : "")}>
        ●　
        {!connected
          ? "Agente sin conexión"
          : phones === undefined
            ? "Teléfono sin verificar"
            : phones
              ? "Teléfono conectado"
              : "No hay teléfono conectado"}
      </div>
      <div
        className={"ping-chip " + pingLevel(ping)}
        title="Latencia al agente local (cada 10 s)"
      >
        <span className="ping-dot" /> {ping ?? "—"} ms
      </div>
      <label
        className="ping-toggle"
        title="Mostrar u ocultar el ping en el teléfono"
      >
        <Smartphone size={15} />
        <input
          type="checkbox"
          role="switch"
          checked={!!showPing}
          disabled={showPing === undefined}
          onChange={() => onTogglePing?.(!showPing)}
        />
      </label>
      <button className="primary" disabled={!connected} onClick={qr}>
        <QrCode size={17} />
        Mostrar QR
      </button>
    </header>
  );
}
