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
  ShieldAlert,
  Trash2,
  Volume2,
} from "lucide-react";
import "./voice-assistant.css";
import { request } from "../api/client";
import { runCactus } from "../api/cactus";

export type EngineStatus =
  "ready" | "listening" | "processing" | "inactive" | "no-mic";

export type ActivationMode = "push-to-talk" | "wake-word";

export type PermissionKey = "media" | "launcher" | "system";

export type CommandStatus =
  "executed" | "cancelled" | "needs-confirmation" | "discarded";

/** Permissions checked by the local command handler. */
export interface VoicePermissions {
  media: boolean;
  launcher: boolean;
  system: boolean;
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
  permissions: { media: true, launcher: true, system: true },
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
}[] = [
  {
    key: "media",
    title: "Música y Volumen",
    detail: "Play/Pausa, Siguiente, Subir/Bajar volumen.",
    icon: Volume2,
  },
  {
    key: "launcher",
    title: "Aplicaciones",
    detail: "Abrir programas .exe de tus accesos directos por nombre.",
    icon: AppWindow,
  },
  {
    key: "system",
    title: "Sistema y hardware",
    detail: "Consultar el uso actual de CPU y RAM.",
    icon: Cpu,
  },
];

const EXAMPLES = [
  "Abre la calculadora",
  "Sube el volumen",
  "Baja el volumen",
  "Nivel de volumen",
  "Silencia el sonido",
  "Activa el sonido",
  "Siguiente canción",
  "Canción anterior",
  "Play pausa",
  "¿Cuánta RAM estoy usando?",
  "Uso de CPU",
];

const BARS = 18;

function idleLevels() {
  return Array.from({ length: BARS }, () => 0.08);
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

  const runLive = useCallback(
    async (onStream?: (stream: MediaStream) => void) => {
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
              const end = Math.max(
                start + 1,
                Math.floor(((i + 1) / BARS) * bins.length),
              );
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
        onStream?.(stream);
        return true;
      } catch {
        if (token.current === mine) {
          setSource("idle");
          setLevels(idleLevels());
        }
        return false;
      }
    },
    [],
  );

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
  const [localSettings, setLocalSettings] = useState(() => {
    try {
      const saved = JSON.parse(localStorage.getItem("voiceAccess") || "{}");
      return {
        ...DEFAULT_SETTINGS,
        enabled: saved.enabled ?? true,
        permissions: { ...DEFAULT_SETTINGS.permissions, ...saved.permissions },
      } as VoiceAssistantSettings;
    } catch {
      return DEFAULT_SETTINGS;
    }
  });
  const [localHistory, setLocalHistory] = useState<CommandHistoryEntry[]>([]);
  const settings = settingsProp ?? localSettings;
  const history = historyProp ?? localHistory;
  const meter = useLevelMeter();
  const [prompt, setPrompt] = useState("What's the weather in Lagos?");
  const [isCommand, setIsCommand] = useState(false);
  const [result, setResult] = useState("");
  const recorder = useRef<MediaRecorder | null>(null);
  const recordingTimer = useRef<number | undefined>(undefined);
  const activeRequest = useRef(0);

  function discardRecording() {
    clearTimeout(recordingTimer.current);
    if (recorder.current) recorder.current.ondataavailable = null;
    recorder.current = null;
    activeRequest.current++;
  }
  useEffect(() => () => discardRecording(), []);
  const [owner, setOwner] = useState<"test" | "ptt" | null>(null);
  const [activity, setActivity] = useState<"listening" | "processing" | null>(
    null,
  );
  const [noMic, setNoMic] = useState(false);
  const [meterNote, setMeterNote] = useState(
    "Pulsa para ver la onda del micrófono.",
  );
  const busy = useRef(false);
  const ownerRef = useRef<"test" | "ptt" | null>(null);
  const pttRef = useRef({ begin: () => {}, end: () => {} });

  function commitSettings(next: VoiceAssistantSettings) {
    localStorage.setItem(
      "voiceAccess",
      JSON.stringify({ enabled: next.enabled, permissions: next.permissions }),
    );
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
      discardRecording();
      busy.current = false;
      setResult("");
      ownerRef.current = null;
      setOwner(null);
      setActivity(null);
      haltMeter();
    }
  }, [settings.enabled, haltMeter]);

  const shown: EngineStatus =
    activity ??
    engineStatus ??
    (settings.enabled ? (noMic ? "no-mic" : "ready") : "inactive");

  const wake = settings.wakeWord.trim() || "Pocket";
  const meterActive = meter.source !== "idle";

  async function infer(input: string | Blob, command = false) {
    if (busy.current || !settings.enabled) return;
    const id = ++activeRequest.current;
    busy.current = true;
    setActivity("processing");
    setIsCommand(command);
    setResult(
      command
        ? "Interpretando la orden…"
        : "Procesando en el PC… La primera descarga del modelo puede tardar varios minutos.",
    );
    let transcript = "";
    try {
      const response =
        command && typeof input === "string"
          ? input
          : await runCactus(input, command);
      if (id !== activeRequest.current) return;
      if (!command) {
        setResult(response);
        return;
      }
      transcript = response.trim();
      const { message, tool } = await request("aiCommand", {
        transcript,
        ...settings.permissions,
      });
      if (id !== activeRequest.current) return;
      setResult(`«${transcript}» · ${message}`);
      pushEntry({
        id: crypto.randomUUID(),
        at: new Date().toISOString(),
        transcript,
        tool,
        toolLabel: message,
        status: "executed",
      });
    } catch (err) {
      if (id !== activeRequest.current) return;
      const error =
        String(err).split("Error: ").pop() ||
        "No se pudo conectar con el agente.";
      setResult(transcript ? `«${transcript}» · ${error}` : error);
      if (transcript)
        pushEntry({
          id: crypto.randomUUID(),
          at: new Date().toISOString(),
          transcript,
          tool: "voz",
          toolLabel: error,
          status: "discarded",
        });
    } finally {
      if (id === activeRequest.current) {
        busy.current = false;
        setActivity(null);
      }
    }
  }

  function recordSpeech(stream: MediaStream) {
    try {
      const rec = new MediaRecorder(stream);
      recorder.current = rec;
      rec.ondataavailable = (event) => {
        if (recorder.current !== rec) return;
        recorder.current = null;
        void infer(event.data, true);
      };
      rec.start();
      recordingTimer.current = window.setTimeout(endPtt, 60000);
    } catch {
      setResult(
        "No se pudo grabar el micrófono. Puedes seleccionar un archivo WAV.",
      );
    }
  }

  async function openMeter(nextOwner: "test" | "ptt") {
    if (nextOwner === "ptt") {
      setIsCommand(true);
      setResult("");
    }
    ownerRef.current = nextOwner;
    setOwner(nextOwner);
    setActivity("listening");
    const live = await meter.runLive(
      nextOwner === "ptt" ? recordSpeech : undefined,
    );
    if (ownerRef.current !== nextOwner) return;
    if (live) {
      setNoMic(false);
      setMeterNote("Señal real del micrófono.");
      return;
    }
    if (nextOwner === "ptt") {
      closeMeter("ptt");
      setNoMic(true);
      setResult("Sin acceso al micrófono. Revisa los permisos de Windows.");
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
      busy.current
    ) {
      return;
    }
    if (ownerRef.current || recorder.current) return;
    void openMeter("ptt");
  }
  function cancelPtt() {
    if (ownerRef.current !== "ptt") return;
    discardRecording();
    closeMeter("ptt");
  }
  function endPtt() {
    clearTimeout(recordingTimer.current);
    if (recorder.current?.state === "recording") recorder.current.stop();
    closeMeter("ptt");
  }
  pttRef.current = { begin: beginPtt, end: endPtt };

  useEffect(() => {
    if (!settings.enabled || settings.activationMode !== "push-to-talk") return;
    function onKeyDown(event: KeyboardEvent) {
      if (event.code !== "Space" || event.repeat) return;
      const target = event.target as HTMLElement | null;
      if (target?.tagName === "INPUT" || target?.tagName === "TEXTAREA") return;
      if (target?.tagName === "BUTTON" && !target.classList.contains("va-ptt"))
        return;
      event.preventDefault();
      pttRef.current.begin();
    }
    function onKeyUp(event: KeyboardEvent) {
      if (event.code !== "Space") return;
      pttRef.current.end();
    }
    window.addEventListener("blur", cancelPtt);
    window.addEventListener("keydown", onKeyDown);
    window.addEventListener("keyup", onKeyUp);
    return () => {
      window.removeEventListener("blur", cancelPtt);
      window.removeEventListener("keydown", onKeyDown);
      window.removeEventListener("keyup", onKeyUp);
    };
  }, [settings.enabled, settings.activationMode]);

  function pushEntry(entry: CommandHistoryEntry) {
    commitHistory([entry, ...history].slice(0, 40));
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
                <span className="va-badge">Procesamiento local</span>
              </div>
              <p className="va-muted">
                Mantén pulsada la barra espaciadora y suelta para ejecutar una
                orden. Prueba «pon el volumen al 30 %» o «abre la calculadora».
              </p>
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
          disabled={
            !settings.enabled || activity === "processing" || owner === "ptt"
          }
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

      <section className="va-card va-cactus">
        <h2>Cactus · Texto, audio e imagen</h2>
        <p className="va-muted">
          El primer uso descarga el modelo correspondiente. El clima usa datos
          fijos de ejemplo. Los archivos WAV solo se transcriben. Las órdenes se
          ejecutan desde el micrófono o los botones de prueba.
        </p>
        <fieldset disabled={!settings.enabled || !!activity}>
          <label className="va-field">
            Consulta de clima
            <input
              type="text"
              maxLength={500}
              value={prompt}
              onChange={(e) => setPrompt(e.target.value)}
            />
          </label>
          <button
            className="va-mic"
            type="button"
            disabled={!prompt.trim()}
            onClick={() => void infer(prompt.trim())}
          >
            Probar clima
          </button>
          <label>
            Transcribir WAV
            <input
              type="file"
              accept=".wav,audio/wav"
              onChange={(e) => {
                const file = e.target.files?.[0];
                e.target.value = "";
                if (file) void infer(file);
              }}
            />
          </label>
          <label>
            Describir foto con Mirage
            <input
              type="file"
              accept="image/png,image/jpeg"
              onChange={(e) => {
                const file = e.target.files?.[0];
                e.target.value = "";
                if (file) void infer(file);
              }}
            />
          </label>
        </fieldset>
        {!isCommand && result && <pre role="status">{result}</pre>}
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
                "va-mode" +
                (settings.activationMode === "push-to-talk" ? " is-on" : "")
              }
              disabled={!!activity}
              aria-pressed={settings.activationMode === "push-to-talk"}
              onClick={() => patch({ activationMode: "push-to-talk" })}
            >
              <span className="va-mode-icon">
                <Keyboard size={18} />
              </span>
              <span className="va-check" aria-hidden>
                {settings.activationMode === "push-to-talk" && (
                  <Check size={16} />
                )}
              </span>
              <span>
                <strong>Pulsar para hablar</strong>
                <em>Push-to-Talk</em>
              </span>
              <p>
                Mantén pulsado el botón o la barra espaciadora mientras hablas.
              </p>
            </button>
            <button
              type="button"
              className={
                "va-mode" +
                (settings.activationMode === "wake-word" ? " is-on" : "")
              }
              disabled={!!activity}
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
              <p>
                Modo de ejemplo. No hay escucha automática en segundo plano.
              </p>
            </button>
          </div>

          {settings.activationMode === "wake-word" && (
            <>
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
                  <p className="va-muted">
                    Suena al detectar la palabra clave.
                  </p>
                </div>
                <Toggle
                  label="Pitido de confirmación al detectar la palabra clave"
                  on={settings.confirmBeep}
                  onChange={(confirmBeep) => patch({ confirmBeep })}
                />
              </div>
            </>
          )}
          {settings.activationMode === "push-to-talk" && (
            <button
              type="button"
              className={"va-ptt" + (owner === "ptt" ? " is-hold" : "")}
              disabled={
                !settings.enabled ||
                owner === "test" ||
                activity === "processing"
              }
              onPointerDown={(event) => {
                if (!event.isPrimary || event.button !== 0) return;
                event.currentTarget.setPointerCapture(event.pointerId);
                beginPtt();
              }}
              onPointerUp={endPtt}
              onPointerCancel={cancelPtt}
            >
              <Mic size={16} />
              {owner === "ptt" ? "Escuchando…" : "Mantén pulsado para hablar"}
            </button>
          )}
          {isCommand && result && (
            <p className="va-reply" role="status">
              {result}
            </p>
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
                <div key={item.key} className="va-perm">
                  <div className="va-perm-top">
                    <span className="va-ico" aria-hidden>
                      <Icon size={17} />
                    </span>
                    <Toggle
                      disabled={!!activity}
                      label={item.title}
                      on={allowed}
                      onChange={(value) =>
                        patch({
                          permissions: {
                            ...settings.permissions,
                            [item.key]: value,
                          },
                        })
                      }
                    />
                  </div>
                  <strong>{item.title}</strong>
                  <p>{item.detail}</p>
                </div>
              );
            })}
          </div>
        </section>
      </div>

      <section className="va-card" aria-label="Comandos de voz">
        <h2>Probar comandos</h2>
        <p className="va-muted">
          Cada botón ejecuta una acción real. Para abrir otra aplicación, di
          «abre» y su nombre en los accesos directos. «Pausa» y «reanuda» envían
          la misma tecla de reproducción y pausa.
        </p>
        <div className="va-chips">
          {EXAMPLES.map((phrase) => (
            <button
              key={phrase}
              type="button"
              className="va-chip"
              onClick={() => void infer(phrase, true)}
              disabled={!settings.enabled || activity !== null}
            >
              {phrase}
            </button>
          ))}
        </div>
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
                  <span className={"va-pill is-" + meta.tone}>
                    {meta.label}
                  </span>
                </div>
              );
            })}
          </div>
        )}
      </section>
    </div>
  );
}
