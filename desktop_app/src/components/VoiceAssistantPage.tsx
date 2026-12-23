import { useCallback, useEffect, useRef, useState } from "react";
import {
  AppWindow,
  AudioLines,
  Bell,
  Check,
  Cpu,
  Ear,
  Keyboard,
  Mic,
  Power,
  ShieldAlert,
  Trash2,
  Volume2,
} from "lucide-react";
import "./voice-assistant.css";

export type EngineStatus =
  | "ready"
  | "listening"
  | "processing"
  | "inactive"
  | "no-mic";

export type ActivationMode = "push-to-talk" | "wake-word";

export type PermissionKey = "media" | "launcher" | "system" | "power";

export type CommandStatus =
  | "executed"
  | "cancelled"
  | "needs-confirmation"
  | "discarded";

/** Local cactus-compute settings. Shape matches a future pc_agent voice API. */
export interface VoicePermissions {
  media: boolean;
  launcher: boolean;
  system: boolean;
  power: boolean;
}

export interface VoiceAssistantSettings {
  enabled: boolean;
  activationMode: ActivationMode;
  wakeWord: string;
  micSensitivity: number;
  listenWindowSec: number;
  confirmBeep: boolean;
  permissions: VoicePermissions;
}

export interface CommandHistoryEntry {
  id: string;
  at: string;
  transcript: string;
  tool: string;
  toolLabel: string;
  status: CommandStatus;
}

export interface VoiceAssistantPageProps {
  settings?: VoiceAssistantSettings;
  onSettingsChange?: (next: VoiceAssistantSettings) => void;
  history?: CommandHistoryEntry[];
  onHistoryChange?: (next: CommandHistoryEntry[]) => void;
  engineStatus?: EngineStatus;
}

const DEFAULT_SETTINGS: VoiceAssistantSettings = {
  enabled: true,
  activationMode: "push-to-talk",
  wakeWord: "Pocket",
  micSensitivity: 55,
  listenWindowSec: 6,
  confirmBeep: true,
  permissions: { media: true, launcher: true, system: true, power: true },
};

const STATUS_LABEL: Record<EngineStatus, string> = {
  ready: "Listo",
  listening: "Escuchando",
  processing: "Procesando",
  inactive: "Inactivo",
  "no-mic": "Sin micrófono",
};

const HISTORY_META: Record<CommandStatus, { label: string; tone: string }> = {
  executed: { label: "Ejecutado", tone: "ok" },
  cancelled: { label: "Cancelado", tone: "muted" },
  "needs-confirmation": { label: "Requiere confirmación", tone: "wait" },
  discarded: { label: "Descartado", tone: "bad" },
};

const PERMISSIONS: {
  key: PermissionKey;
  title: string;
  detail: string;
  icon: typeof Volume2;
  critical?: boolean;
}[] = [
  {
    key: "media",
    title: "Música y Volumen",
    detail: "Play/Pausa, Siguiente, Subir/Bajar volumen.",
    icon: Volume2,
  },
  {
    key: "launcher",
    title: "Lanzador de apps y scripts",
    detail: "Abrir Steam, Discord, OBS y scripts locales.",
    icon: AppWindow,
  },
  {
    key: "system",
    title: "Sistema y hardware",
    detail: "Consultar CPU/RAM, procesos pesados y ping.",
    icon: Cpu,
  },
  {
    key: "power",
    title: "Energía",
    detail: "Apagar, reiniciar o cerrar sesión.",
    icon: Power,
    critical: true,
  },
];

type Example = {
  phrase: string;
  tool: string;
  toolLabel: string;
  permission: PermissionKey;
  permissionLabel: string;
  reply: string;
  needsConfirm?: boolean;
};

const EXAMPLES: Example[] = [
  {
    phrase: "Pausa la música",
    tool: "media.pause",
    toolLabel: "Música · Pausa",
    permission: "media",
    permissionLabel: "Música y Volumen",
    reply: "Listo. Puse la música en pausa.",
  },
  {
    phrase: "Abre Steam",
    tool: "launcher.open",
    toolLabel: "Lanzador · Steam",
    permission: "launcher",
    permissionLabel: "Lanzador de apps y scripts",
    reply: "Abriendo Steam.",
  },
  {
    phrase: "¿Cuánta RAM estoy usando?",
    tool: "system.memory",
    toolLabel: "Sistema · RAM",
    permission: "system",
    permissionLabel: "Sistema y hardware",
    reply: "Estás usando 11.4 GB de 32 GB (36%).",
  },
  {
    phrase: "Apaga el PC en 30 min",
    tool: "power.shutdown",
    toolLabel: "Energía · Apagar",
    permission: "power",
    permissionLabel: "Energía",
    reply: "Apagado programado para dentro de 30 minutos.",
    needsConfirm: true,
  },
];

const BARS = 18;

function idleLevels() {
  return Array.from({ length: BARS }, () => 0.08);
}

function delay(ms: number) {
  return new Promise((resolve) => window.setTimeout(resolve, ms));
}

function playBeep() {
  const Ctx = window.AudioContext;
  if (!Ctx) return;
  const ctx = new Ctx();
  const osc = ctx.createOscillator();
  const gain = ctx.createGain();
  osc.frequency.value = 880;
  osc.type = "sine";
  gain.gain.setValueAtTime(0.0001, ctx.currentTime);
  gain.gain.exponentialRampToValueAtTime(0.07, ctx.currentTime + 0.02);
  gain.gain.exponentialRampToValueAtTime(0.0001, ctx.currentTime + 0.16);
  osc.connect(gain);
  gain.connect(ctx.destination);
  osc.start();
  osc.stop(ctx.currentTime + 0.18);
  osc.onended = () => void ctx.close();
}

function useLevelMeter() {
  const stopRef = useRef<() => void>(() => {});
  const token = useRef(0);
  const [levels, setLevels] = useState<number[]>(idleLevels);
  const [source, setSource] = useState<"idle" | "live" | "sim">("idle");

  const halt = useCallback(() => {
    token.current += 1;
    stopRef.current();
    stopRef.current = () => {};
    setSource("idle");
    setLevels(idleLevels());
  }, []);

  const runSim = useCallback(() => {
    token.current += 1;
    stopRef.current();
    setSource("sim");
    let frame = 0;
    let raf = 0;
    const tick = () => {
      frame += 1;
      setLevels(
        Array.from({ length: BARS }, (_, i) => {
          const a = Math.abs(Math.sin(frame / 7 + i * 0.48));
          const b = 0.4 + 0.6 * Math.abs(Math.sin(frame / 13 + i * 1.3));
          return 0.15 + a * b * 0.85;
        }),
      );
      raf = requestAnimationFrame(tick);
    };
    raf = requestAnimationFrame(tick);
    stopRef.current = () => cancelAnimationFrame(raf);
  }, []);

  const runLive = useCallback(async () => {
    token.current += 1;
    const mine = token.current;
    stopRef.current();
    stopRef.current = () => {};
    if (!navigator.mediaDevices?.getUserMedia) return false;
    try {
      const stream = await navigator.mediaDevices.getUserMedia({
        audio: { echoCancellation: true, noiseSuppression: true },
      });
      if (token.current !== mine) {
        stream.getTracks().forEach((track) => track.stop());
        return false;
      }
      const ctx = new AudioContext();
      const analyser = ctx.createAnalyser();
      analyser.fftSize = 128;
      analyser.smoothingTimeConstant = 0.72;
      ctx.createMediaStreamSource(stream).connect(analyser);
      const bins = new Uint8Array(analyser.frequencyBinCount);
      let raf = 0;
      const tick = () => {
        analyser.getByteFrequencyData(bins);
        setLevels(
          Array.from({ length: BARS }, (_, i) => {
            const start = Math.floor((i / BARS) * bins.length);
            const end = Math.max(start + 1, Math.floor(((i + 1) / BARS) * bins.length));
            let sum = 0;
            for (let k = start; k < end; k++) sum += bins[k];
            return Math.max(0.08, sum / (end - start) / 255);
          }),
        );
        raf = requestAnimationFrame(tick);
      };
      raf = requestAnimationFrame(tick);
      setSource("live");
      stopRef.current = () => {
        cancelAnimationFrame(raf);
        stream.getTracks().forEach((track) => track.stop());
        void ctx.close();
      };
      return true;
    } catch {
      if (token.current === mine) {
        setSource("idle");
        setLevels(idleLevels());
      }
      return false;
    }
  }, []);

  useEffect(
    () => () => {
      token.current += 1;
      stopRef.current();
    },
    [],
  );

  return { levels, source, runSim, runLive, halt };
}

function Toggle({
  on,
  onChange,
  label,
  disabled = false,
}: {
  on: boolean;
  onChange: (next: boolean) => void;
  label: string;
  disabled?: boolean;
}) {
  return (
    <input
      type="checkbox"
      role="switch"
      aria-label={label}
      checked={on}
      disabled={disabled}
      onChange={(event) => onChange(event.target.checked)}
    />
  );
}

export function VoiceAssistantPage({
  settings: settingsProp,
  onSettingsChange,
  history: historyProp,
  onHistoryChange,
  engineStatus,
}: VoiceAssistantPageProps = {}) {
  const [localSettings, setLocalSettings] = useState(DEFAULT_SETTINGS);
  const [localHistory, setLocalHistory] = useState<CommandHistoryEntry[]>([]);
  const settings = settingsProp ?? localSettings;
  const history = historyProp ?? localHistory;
  const meter = useLevelMeter();
  const [owner, setOwner] = useState<"test" | "ptt" | null>(null);
  const [activity, setActivity] = useState<"listening" | "processing" | null>(null);
  const [noMic, setNoMic] = useState(false);
  const [meterNote, setMeterNote] = useState(
    "Pulsa para ver la onda del micrófono.",
  );
  const [stage, setStage] = useState<"idle" | "hear" | "tool" | "done">("idle");
  const [feedback, setFeedback] = useState<{ tone: string; text: string } | null>(
    null,
  );
  const [pending, setPending] = useState<{
    entryId: string;
    reply: string;
  } | null>(null);
  const busy = useRef(false);
  const ownerRef = useRef<"test" | "ptt" | null>(null);
  const confirmRef = useRef<HTMLButtonElement>(null);
  const pttRef = useRef({ begin: () => {}, end: () => {} });

  function commitSettings(next: VoiceAssistantSettings) {
    setLocalSettings(next);
    onSettingsChange?.(next);
  }
  function patch(partial: Partial<VoiceAssistantSettings>) {
    commitSettings({ ...settings, ...partial });
  }
  function commitHistory(next: CommandHistoryEntry[]) {
    setLocalHistory(next);
    onHistoryChange?.(next);
  }

  const haltMeter = meter.halt;
  useEffect(() => {
    if (!settings.enabled) {
      ownerRef.current = null;
      setOwner(null);
      setActivity(null);
      haltMeter();
    }
  }, [settings.enabled, haltMeter]);

  useEffect(() => {
    if (pending) confirmRef.current?.focus();
  }, [pending]);

  const shown: EngineStatus =
    activity ??
    engineStatus ??
    (settings.enabled ? (noMic ? "no-mic" : "ready") : "inactive");

  const wake = settings.wakeWord.trim() || "Pocket";
  const meterActive = meter.source !== "idle";

  async function openMeter(nextOwner: "test" | "ptt") {
    ownerRef.current = nextOwner;
    setOwner(nextOwner);
    setActivity("listening");
    const live = await meter.runLive();
    if (ownerRef.current !== nextOwner) return;
    if (live) {
      setNoMic(false);
      setMeterNote("Señal real del micrófono.");
      return;
    }
    setNoMic(true);
    setMeterNote(
      "Micrófono no disponible en este entorno. Mostrando una onda simulada.",
    );
    meter.runSim();
  }

  function closeMeter(which: "test" | "ptt") {
    if (ownerRef.current !== which) return;
    ownerRef.current = null;
    setOwner(null);
    setActivity((current) => (current === "listening" ? null : current));
    meter.halt();
    setMeterNote(
      noMic
        ? "Sin micrófono. La próxima prueba volverá a usar una onda simulada."
        : "Pulsa para ver la onda del micrófono.",
    );
  }

  async function toggleTest() {
    if (!settings.enabled || activity === "processing") return;
    if (owner === "test") {
      closeMeter("test");
      return;
    }
    await openMeter("test");
  }

  function beginPtt() {
    if (
      !settings.enabled ||
      settings.activationMode !== "push-to-talk" ||
      owner === "test" ||
      activity === "processing" ||
      pending
    ) {
      return;
    }
    if (ownerRef.current === "ptt") return;
    void openMeter("ptt");
  }
  function endPtt() {
    closeMeter("ptt");
  }
  pttRef.current = { begin: beginPtt, end: endPtt };

  useEffect(() => {
    if (!settings.enabled || settings.activationMode !== "push-to-talk") return;
    function onKeyDown(event: KeyboardEvent) {
      if (event.code !== "Space" || event.repeat) return;
      const target = event.target as HTMLElement | null;
      if (target?.tagName === "INPUT" || target?.tagName === "TEXTAREA") return;
      if (target?.tagName === "BUTTON" && !target.classList.contains("va-ptt")) return;
      event.preventDefault();
      pttRef.current.begin();
    }
    function onKeyUp(event: KeyboardEvent) {
      if (event.code !== "Space") return;
      pttRef.current.end();
    }
    window.addEventListener("keydown", onKeyDown);
    window.addEventListener("keyup", onKeyUp);
    return () => {
      window.removeEventListener("keydown", onKeyDown);
      window.removeEventListener("keyup", onKeyUp);
    };
  }, [settings.enabled, settings.activationMode]);

  function pushEntry(entry: CommandHistoryEntry) {
    commitHistory([entry, ...history].slice(0, 40));
  }

  async function runExample(example: Example) {
    if (busy.current || pending) return;
    busy.current = true;
    setStage("hear");
    if (!settings.enabled || !settings.permissions[example.permission]) {
      const why = !settings.enabled
        ? "El asistente está desactivado."
        : `«${example.permissionLabel}» no está permitido.`;
      pushEntry(makeEntry(example, "discarded"));
      setFeedback({ tone: "bad", text: why });
      setStage("done");
      busy.current = false;
      return;
    }
    setActivity("listening");
    setFeedback({
      tone: "live",
      text:
        settings.activationMode === "wake-word"
          ? `Palabra clave «${wake}» detectada. Escuchando «${example.phrase}».`
          : `Pulsación recibida. Escuchando «${example.phrase}».`,
    });
    await delay(settings.activationMode === "wake-word" ? 620 : 380);
    if (settings.activationMode === "wake-word" && settings.confirmBeep) playBeep();
    setActivity("processing");
    setStage("tool");
    setFeedback({
      tone: "live",
      text: `Llamando a ${example.tool}…`,
    });
    await delay(680);
    if (example.needsConfirm) {
      const entry = makeEntry(example, "needs-confirmation");
      pushEntry(entry);
      setPending({ entryId: entry.id, reply: example.reply });
      setFeedback({
        tone: "wait",
        text: "Energía siempre pide confirmación antes de continuar.",
      });
      setStage("done");
      setActivity(null);
      busy.current = false;
      return;
    }
    pushEntry(makeEntry(example, "executed"));
    setFeedback({ tone: "ok", text: example.reply });
    setStage("done");
    setActivity(null);
    busy.current = false;
  }

  function resolvePending(accept: boolean) {
    if (!pending) return;
    commitHistory(
      history.map((entry) =>
        entry.id === pending.entryId
          ? { ...entry, status: accept ? "executed" : "cancelled" }
          : entry,
      ),
    );
    setFeedback(
      accept
        ? { tone: "ok", text: pending.reply }
        : { tone: "muted", text: "Apagado cancelado. El PC sigue encendido." },
    );
    setPending(null);
  }

  return (
    <div className="va">
      <section className="va-card va-hero" aria-label="Estado del motor local">
        <div className="va-top">
          <div className="va-title">
            <span className="va-hero-icon" aria-hidden>
              <AudioLines size={22} />
            </span>
            <div>
              <span className="va-kicker">cactus-compute</span>
              <div className="va-title-row">
                <h1>Asistente de Voz IA</h1>
                <span className="va-badge">Local · Privado (&lt; 50 MB)</span>
              </div>
              <p className="va-muted">Motor local en el PC. El audio no sale del equipo.</p>
            </div>
          </div>
          <div className="va-actions">
            <span
              className={
                "va-status is-" + (shown === "no-mic" ? "nomic" : shown)
              }
              role="status"
              aria-live="polite"
            >
              <i />
              {STATUS_LABEL[shown]}
            </span>
            <div className="va-master">
              <div>
                <strong>{settings.enabled ? "Activado" : "Desactivado"}</strong>
                <span>Interruptor maestro</span>
              </div>
              <Toggle
                label="Activar o desactivar el asistente"
                on={settings.enabled}
                onChange={(enabled) => patch({ enabled })}
              />
            </div>
          </div>
        </div>
        <button
          type="button"
          className={"va-mic" + (owner === "test" ? " is-on" : "")}
          onClick={() => void toggleTest()}
          disabled={!settings.enabled || activity === "processing" || owner === "ptt"}
        >
          <Mic size={18} />
          {owner === "test" ? "Detener prueba" : "Probar micrófono"}
        </button>
        <div
          className={"va-meter" + (meterActive ? " is-live" : " is-idle")}
          aria-hidden
        >
          {meter.levels.map((level, index) => (
            <span
              key={index}
              style={{ transform: `scaleY(${meterActive ? level : 0.12})` }}
            />
          ))}
        </div>
        <p className="va-note">{meterNote}</p>
      </section>

      <div className="va-grid">
        <section className="va-card" aria-label="Modo de activación">
          <div className="va-card-head">
            <div>
              <span className="va-kicker">Anti falsos positivos</span>
              <h2>Modo de activación</h2>
            </div>
          </div>
          <div className="va-modes">
            <button
              type="button"
              className={
                "va-mode" + (settings.activationMode === "push-to-talk" ? " is-on" : "")
              }
              aria-pressed={settings.activationMode === "push-to-talk"}
              onClick={() => patch({ activationMode: "push-to-talk" })}
            >
              <span className="va-mode-icon">
                <Keyboard size={18} />
              </span>
              <span className="va-check" aria-hidden>
                {settings.activationMode === "push-to-talk" && <Check size={16} />}
              </span>
              <span>
                <strong>Pulsar para hablar</strong>
                <em>Push-to-Talk</em>
              </span>
              <p>0% falsos positivos, ideal en llamadas o con ruido.</p>
            </button>
            <button
              type="button"
              className={
                "va-mode" + (settings.activationMode === "wake-word" ? " is-on" : "")
              }
              aria-pressed={settings.activationMode === "wake-word"}
              onClick={() => patch({ activationMode: "wake-word" })}
            >
              <span className="va-mode-icon">
                <Ear size={18} />
              </span>
              <span className="va-check" aria-hidden>
                {settings.activationMode === "wake-word" && <Check size={16} />}
              </span>
              <span>
                <strong>Palabra de activación</strong>
                <em>Wake Word</em>
              </span>
              <p>Escucha en segundo plano solo cuando dices tu palabra clave.</p>
            </button>
          </div>

          <label className="va-field">
            <span>
              Palabra de activación
              <b>{wake}</b>
            </span>
            <input
              type="text"
              value={settings.wakeWord}
              maxLength={24}
              autoComplete="off"
              spellCheck={false}
              placeholder="Pocket, Jarvis, Computador"
              onChange={(event) => patch({ wakeWord: event.target.value })}
            />
            <span className="va-preview">Di: {wake}, pausa la música</span>
          </label>

          <div className="va-sliders">
            <label className="va-field">
              <span className="va-slider-label">
                Sensibilidad del micrófono
                <b>{settings.micSensitivity}%</b>
              </span>
              <input
                type="range"
                min={0}
                max={100}
                value={settings.micSensitivity}
                onChange={(event) =>
                  patch({ micSensitivity: Number(event.target.value) })
                }
              />
            </label>
            <label className="va-field">
              <span className="va-slider-label">
                Tiempo de escucha tras activarse
                <b>{settings.listenWindowSec} s</b>
              </span>
              <input
                type="range"
                min={3}
                max={10}
                step={1}
                value={settings.listenWindowSec}
                onChange={(event) =>
                  patch({ listenWindowSec: Number(event.target.value) })
                }
              />
            </label>
          </div>

          <div className="va-beep">
            <div>
              <strong>Pitido de confirmación</strong>
              <p className="va-muted">Suena al detectar la palabra clave.</p>
            </div>
            <Toggle
              label="Pitido de confirmación al detectar la palabra clave"
              on={settings.confirmBeep}
              onChange={(confirmBeep) => patch({ confirmBeep })}
            />
          </div>

          {settings.activationMode === "push-to-talk" && (
            <button
              type="button"
              className={"va-ptt" + (owner === "ptt" ? " is-hold" : "")}
              disabled={!settings.enabled || owner === "test" || activity === "processing"}
              onPointerDown={(event) => {
                event.currentTarget.setPointerCapture(event.pointerId);
                beginPtt();
              }}
              onPointerUp={endPtt}
              onPointerCancel={endPtt}
            >
              <Mic size={16} />
              {owner === "ptt" ? "Escuchando…" : "Mantén pulsado para hablar"}
            </button>
          )}
        </section>

        <section className="va-card" aria-label="Acciones permitidas">
          <div className="va-card-head">
            <div>
              <span className="va-kicker">Permisos y seguridad</span>
              <h2>Acciones permitidas</h2>
            </div>
            <ShieldAlert size={18} color="#ffcf5b" />
          </div>
          <p className="va-muted">
            Elige qué puede controlar el asistente en este PC.
          </p>
          <div className="va-perms" style={{ marginTop: 12 }}>
            {PERMISSIONS.map((item) => {
              const Icon = item.icon;
              const allowed = settings.permissions[item.key];
              return (
                <div
                  key={item.key}
                  className={"va-perm" + (item.critical ? " is-critical" : "")}
                >
                  <div className="va-perm-top">
                    <span className="va-ico" aria-hidden>
                      <Icon size={17} />
                    </span>
                    <Toggle
                      label={item.title}
                      on={allowed}
                      onChange={(value) =>
                        patch({
                          permissions: { ...settings.permissions, [item.key]: value },
                        })
                      }
                    />
                  </div>
                  <strong>{item.title}</strong>
                  <p>{item.detail}</p>
                  {item.critical && (
                    <span className="va-badge va-badge-warn">
                      Protección crítica · Siempre pide confirmación
                    </span>
                  )}
                </div>
              );
            })}
          </div>
        </section>
      </div>

      <section className="va-card" aria-label="Comandos de ejemplo">
        <span className="va-kicker">Prueba rápida</span>
        <h2>Comandos de ejemplo</h2>
        <p className="va-muted">
          Pulsa una frase para simular detección, herramienta y respuesta.
        </p>
        <div className="va-chips">
          {EXAMPLES.map((example) => (
            <button
              key={example.phrase}
              type="button"
              className="va-chip"
              onClick={() => void runExample(example)}
              disabled={activity !== null || pending !== null}
            >
              {example.phrase}
            </button>
          ))}
        </div>
        <div className="va-pipeline" data-stage={stage}>
          <span>1 · Detección</span>
          <span>2 · Tool calling</span>
          <span>3 · Respuesta</span>
        </div>
        {feedback && (
          <div className={"va-reply is-" + feedback.tone} aria-live="polite">
            <strong>Asistente</strong>
            <p>{feedback.text}</p>
          </div>
        )}
      </section>

      <section className="va-card" aria-label="Historial reciente">
        <div className="va-history-head">
          <div>
            <span className="va-kicker">Sesión local</span>
            <h2>Historial reciente</h2>
          </div>
          <button
            type="button"
            className="va-clear"
            disabled={history.length === 0}
            onClick={() => commitHistory([])}
          >
            <Trash2 size={15} />
            Limpiar historial
          </button>
        </div>
        {history.length === 0 ? (
          <p className="va-empty">
            Todavía no hay comandos. Prueba una frase de ejemplo.
          </p>
        ) : (
          <div className="va-list">
            {history.map((entry) => {
              const meta = HISTORY_META[entry.status];
              const time = new Date(entry.at).toLocaleTimeString("es-CO", {
                hour: "2-digit",
                minute: "2-digit",
              });
              return (
                <div className="va-row" key={entry.id}>
                  <span className="va-time">{time}</span>
                  <div>
                    <strong>{entry.transcript}</strong>
                    <span className="va-tool">
                      {entry.toolLabel} · {entry.tool}
                    </span>
                  </div>
                  <span className={"va-pill is-" + meta.tone}>{meta.label}</span>
                </div>
              );
            })}
          </div>
        )}
      </section>

      {pending && (
        <div
          className="va-modal"
          role="presentation"
          onMouseDown={(event) => {
            if (event.target === event.currentTarget) resolvePending(false);
          }}
        >
          <div
            className="va-dialog"
            role="dialog"
            aria-modal="true"
            aria-labelledby="va-power-title"
          >
            <span className="va-badge va-badge-warn">
              <Bell size={13} /> Energía
            </span>
            <h2 id="va-power-title">Confirmar apagado</h2>
            <p className="va-muted">
              El asistente quiere ejecutar <b>power.shutdown</b>: apagar el PC en
              30 minutos. Esta acción siempre pide confirmación.
            </p>
            <div className="va-dialog-actions">
              <button type="button" onClick={() => resolvePending(false)}>
                Cancelar
              </button>
              <button
                type="button"
                className="va-danger"
                ref={confirmRef}
                onClick={() => resolvePending(true)}
              >
                Confirmar apagado
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}

function makeEntry(example: Example, status: CommandStatus): CommandHistoryEntry {
  return {
    id: crypto.randomUUID(),
    at: new Date().toISOString(),
    transcript: example.phrase,
    tool: example.tool,
    toolLabel: example.toolLabel,
    status,
  };
}
