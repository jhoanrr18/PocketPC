import { request } from "../api/client";
import { useEffect, useRef, useState } from "react";
import {
  AudioLines,
  MonitorPlay,
  Music2,
  Pause,
  Play,
  SkipBack,
  SkipForward,
  Sparkles,
  Waves,
} from "lucide-react";
import type { MarginStyle, MediaInfo, Settings } from "../api/client";

const BAND_COUNT = 20;

export type BandsRef = { current: number[] };

const styleOptions: [MarginStyle, string, typeof Waves][] = [
  ["waves", "Olas", Waves],
  ["bars", "Minipilares", AudioLines],
  ["pulse", "Pulsos", Sparkles],
];

function imageSource(thumbnail?: string | null) {
  if (!thumbnail) return "";
  if (thumbnail.startsWith("/9j")) return "data:image/jpeg;base64," + thumbnail;
  if (thumbnail.startsWith("iVBOR"))
    return "data:image/png;base64," + thumbnail;
  if (thumbnail.startsWith("UklGR"))
    return "data:image/webp;base64," + thumbnail;
  if (thumbnail.startsWith("R0lGO"))
    return "data:image/gif;base64," + thumbnail;
  return "";
}

function formatTime(ms?: number) {
  const total = Math.max(0, Math.round((ms ?? 0) / 1000));
  const minutes = Math.floor(total / 60);
  const seconds = total % 60;
  return `${minutes}:${seconds.toString().padStart(2, "0")}`;
}

function AudioBars({ bands }: { bands: BandsRef }) {
  const ref = useRef<HTMLDivElement>(null);
  useEffect(() => {
    let raf = 0;
    let previous: number[] | undefined;
    const tick = () => {
      const bars = ref.current?.children;
      const values = bands.current;
      if (bars && previous !== values) {
        previous = values;
        for (let i = 0; i < bars.length; i++) {
          const value = values[i] ?? 0;
          (bars[i] as HTMLElement).style.height =
            Math.max(4, Math.round((value || 0) * 100)) + "%";
        }
      }
      raf = requestAnimationFrame(tick);
    };
    tick();
    return () => cancelAnimationFrame(raf);
  }, [bands]);
  return (
    <div className="audio-bars" ref={ref} aria-hidden>
      {Array.from({ length: BAND_COUNT }, (_, index) => (
        <span className="audio-bar" key={index} />
      ))}
    </div>
  );
}

export function NowPlayingSection({
  media,
  bands,
  settings,
  onChange,
  onAction,
}: {
  media: MediaInfo | null;
  bands: BandsRef;
  settings: Settings["media"];
  onChange: (patch: Partial<Settings["media"]>) => void;
  onAction: (action: string) => void;
}) {
  const [issue, setIssue] = useState("");
  async function openMusic(provider: string) {
    setIssue("");
    try {
      await request("musicApp", provider);
    } catch {
      setIssue("No se pudo abrir la aplicación. Comprueba que esté instalada.");
    }
  }
  const available = !!media?.available && !!media?.title;
  const playing = media?.status === "playing";
  const art = imageSource(media?.thumbnail);
  const progress = media?.durationMs
    ? Math.min(1, (media.positionMs ?? 0) / media.durationMs)
    : 0;

  return (
    <>
      <article className="now-playing">
        <details className="music-links">
          <summary>Conectar con Spotify / App de música</summary>
          <div className="quick-actions">
            <button onClick={() => openMusic("spotify")}>Abrir Spotify</button>
            <button onClick={() => openMusic("youtube")}>
              Abrir YouTube Music
            </button>
          </div>
          {issue && <p role="alert">{issue}</p>}
        </details>
        <div className="now-head">
          <div className="now-art" aria-hidden>
            {art ? (
              <img src={art} alt="" />
            ) : (
              <Music2 size={30} className={playing ? "spin-slow" : ""} />
            )}
          </div>
          <div className="now-info">
            <strong>{available ? media?.title : "Sin reproducción"}</strong>
            <span className="now-artist">
              {available
                ? media?.artist || media?.album || "Artista desconocido"
                : "Abre Spotify, YouTube Music o cualquier reproductor"}
            </span>
            {available && (
              <span className="now-badge">
                {media?.source || "Reproductor"}
                {playing ? " · Reproduciendo" : " · En pausa"}
              </span>
            )}
          </div>
        </div>
        <div className="now-progress">
          <span>{formatTime(media?.positionMs)}</span>
          <div className="now-track">
            <i style={{ width: progress * 100 + "%" }} />
          </div>
          <span>{formatTime(media?.durationMs)}</span>
        </div>
        <div className="now-controls">
          <button
            className="icon-btn"
            title="Anterior"
            disabled={!available}
            onClick={() => onAction("prev_track")}
          >
            <SkipBack size={18} />
          </button>
          <button
            className="now-play"
            title="Reproducir / Pausar"
            disabled={!available}
            onClick={() => onAction("play_pause")}
          >
            {playing ? <Pause size={22} /> : <Play size={22} />}
          </button>
          <button
            className="icon-btn"
            title="Siguiente"
            disabled={!available}
            onClick={() => onAction("next_track")}
          >
            <SkipForward size={18} />
          </button>
        </div>
        {playing && <AudioBars bands={bands} />}
        <p className="hint now-hint">
          Espectro de audio real capturado del sistema. Compatible con Spotify,
          YouTube Music y cualquier reproductor de Windows.
        </p>
      </article>

      <article>
        <div className="integration-head">
          <span
            className={
              "integration-dot " + (settings.reactiveMargins ? "on" : "off")
            }
          />
          <h2>Efectos en los márgenes al ritmo de la música</h2>
        </div>
        <p className="hint">
          Dibuja un overlay reactivo alrededor de la ventana (sin bloquear tus
          clics) que late con la música y usa la paleta del tema actual.
        </p>
        <label className="row">
          <span>
            <MonitorPlay size={15} /> Activar efectos reactivos
          </span>
          <input
            type="checkbox"
            role="switch"
            checked={settings.reactiveMargins}
            onChange={() =>
              onChange({ reactiveMargins: !settings.reactiveMargins })
            }
          />
        </label>
        <div className="chart-switch margin-styles">
          {styleOptions.map(([id, label, Icon]) => (
            <button
              key={id}
              className={
                "chart-tab" + (id === settings.marginStyle ? " is-active" : "")
              }
              aria-current={id === settings.marginStyle}
              onClick={() =>
                onChange({ marginStyle: id, reactiveMargins: true })
              }
            >
              <Icon size={16} /> {label}
            </button>
          ))}
        </div>
        <label className="row">
          <span>Mostrar la tarjeta «Sonando ahora» en el teléfono</span>
          <input
            type="checkbox"
            role="switch"
            checked={settings.showNowPlaying}
            onChange={() =>
              onChange({ showNowPlaying: !settings.showNowPlaying })
            }
          />
        </label>
        <small className="threads-note">
          Estas preferencias se guardan en el agente y se sincronizan con la app
          móvil.
        </small>
      </article>
    </>
  );
}
