import { MonitorSmartphone, QrCode } from "lucide-react";
export function TopBar({
  phones,
  qr,
  connected,
}: {
  phones?: number;
  qr: () => void;
  connected: boolean;
}) {
  return (
    <header>
      <MonitorSmartphone size={26} />
      <strong>Pocket PC</strong>
      <span>v1.0.0</span>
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
      <button className="primary" disabled={!connected} onClick={qr}>
        <QrCode size={17} />
        Mostrar QR
      </button>
    </header>
  );
}
