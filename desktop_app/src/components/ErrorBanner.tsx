import { useState } from "react";
import { AlertTriangle, Check, Copy, RotateCw, X } from "lucide-react";
import type { ConnectionError } from "../utils/connectionErrors";

export function ErrorBanner({
  error,
  onRetry,
  onDismiss,
}: {
  error: ConnectionError;
  onRetry: () => void;
  onDismiss: () => void;
}) {
  const [copied, setCopied] = useState(false);

  async function copyCommand() {
    if (!error.copyCommand) return;
    try {
      await navigator.clipboard.writeText(error.copyCommand);
      setCopied(true);
      window.setTimeout(() => setCopied(false), 2500);
    } catch {
      setCopied(false);
    }
  }

  return (
    <div className="error-banner" role="alert">
      <div className="error-head">
        <AlertTriangle size={18} />
        <strong>{error.title}</strong>
        <button
          className="error-close"
          aria-label="Cerrar aviso"
          onClick={onDismiss}
        >
          <X size={16} />
        </button>
      </div>
      <p>{error.cause}</p>
      <ol>
        {error.steps.map((step) => (
          <li key={step}>{step}</li>
        ))}
      </ol>
      {error.copyCommand && <code>{error.copyCommand}</code>}
      <div className="error-actions">
        <button className="primary" onClick={onRetry}>
          <RotateCw size={16} />
          Reintentar conexión
        </button>
        {error.copyCommand && (
          <button onClick={copyCommand}>
            {copied ? <Check size={16} /> : <Copy size={16} />}
            {copied ? "Comando copiado" : "Copiar comando Firewall"}
          </button>
        )}
      </div>
    </div>
  );
}
