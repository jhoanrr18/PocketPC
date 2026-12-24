export type ConnectionErrorKind = "agent" | "timeout" | "auth" | "ws" | "unknown";

export type ConnectionError = {
  kind: ConnectionErrorKind;
  title: string;
  cause: string;
  steps: string[];
  copyCommand?: string;
};

export function firewallCommand(port: number) {
  if (!Number.isInteger(port) || port < 1 || port > 65535) return "";
  const name = "PocketPC-Agent-LAN-TCP-" + port;
  return `if (!(Get-NetFirewallRule -Name "${name}" -ErrorAction SilentlyContinue)) { New-NetFirewallRule -Name "${name}" -DisplayName "Pocket PC Agent TCP ${port} LAN" -Direction Inbound -Program "$env:APPDATA\\pocketpc-admin\\agent\\PocketPCAgent.exe" -LocalPort ${port} -Protocol TCP -RemoteAddress LocalSubnet -Action Allow -Profile Any }`;
}

function readMessage(error: unknown): string {
  if (error instanceof Error) return error.message;
  if (typeof error === "string") return error;
  return String(error ?? "");
}

function clean(text: string): string {
  return text
    .replace(/^error invoking remote method '[^']*':\s*/i, "")
    .replace(/^(error|typeerror|domexception):\s*/i, "")
    .trim();
}

/**
 * Convierte cualquier fallo de conexión en un diagnóstico accionable, sin
 * mostrar nunca errores técnicos crudos ni genéricos.
 */
export function diagnoseConnectionError(error: unknown): ConnectionError {
  const cleaned = clean(readMessage(error));
  const text = cleaned.toLowerCase();

  if (
    /(401|403|token inválido|token invalido|invalid token|unauthorized|forbidden|no autorizado)/.test(
      text,
    )
  ) {
    return {
      kind: "auth",
      title: "Token de acceso incorrecto",
      cause: "El agente rechazó el token de seguridad de esta aplicación.",
      steps: [
        "Vuelve a escanear el QR desde el teléfono para renovar el token.",
        "Si persiste, revisa que el token de pc_agent/config.json coincida con el agente en ejecución.",
        "El token debe tener al menos 32 caracteres.",
      ],
    };
  }

  if (/(timeout|timed out|aborted|tardó|tardo|demasiado)/.test(text)) {
    return {
      kind: "timeout",
      title: "El agente no respondió a tiempo",
      cause:
        "El agente podría seguir iniciándose o la conexión podría haberse interrumpido.",
      steps: [
        "Comprueba que el agente esté iniciado y pulsa Reintentar conexión.",
        "Para el acceso desde el móvil revisa la regla de red local en Avanzado.",
        "Confirma que el teléfono y el PC estén en la misma red.",
      ],
    };
  }

  if (
    /(econnrefused|fetch failed|failed to fetch|failed host lookup|enotfound|unreachable|no se pudo conectar al agente)/.test(
      text,
    )
  ) {
    return {
      kind: "agent",
      title: "El agente del PC no está en ejecución",
      cause:
        "No hay respuesta en el puerto del agente; probablemente PocketPCAgent.exe no está abierto.",
      steps: [
        "Inicia el agente desde el icono de la barra de tareas o abriendo PocketPCAgent.exe.",
        "Si ya está abierto, selecciona su config.json con «Elegir config.json» o pulsa «Reintentar».",
        "Verifica que el agente muestre el puerto 8000 activo.",
      ],
    };
  }

  if (/config\.json|configuraci[óo]n/.test(text)) {
    return {
      kind: "agent",
      title: "Selecciona el agente para vincularlo",
      cause:
        "Esta aplicación todavía no está enlazada a un agente Pocket PC en ejecución.",
      steps: [
        "Abre PocketPCAgent.exe en el PC, o usa el agente incluido.",
        "Pulsa «Elegir config.json» y selecciona el config.json del agente.",
        "Luego pulsa «Reintentar» para conectar.",
      ],
    };
  }

  return {
    kind: "unknown",
    title: "No se pudo conectar con el agente",
    cause: cleaned || "Ocurrió un error inesperado al contactar el agente local.",
    steps: [
      "Verifica que PocketPCAgent.exe esté en ejecución.",
      "Pulsa «Reintentar conexión».",
      "Si el problema continúa, revisa pc_agent/config.json.",
    ],
  };
}

/**
 * Diagnóstico para la caída del canal de métricas en vivo (/ws/stats).
 */
export function websocketDisconnected(): ConnectionError {
  return {
    kind: "ws",
    title: "Se perdió el canal de métricas en vivo",
    cause: "El WebSocket /ws/stats se desconectó del agente.",
    steps: [
      "La reconexión es automática; espera unos segundos.",
      "Si no vuelve, comprueba que PocketPCAgent.exe siga en ejecución.",
      "Pulsa «Reintentar conexión» para forzarla ahora.",
    ],
  };
}
