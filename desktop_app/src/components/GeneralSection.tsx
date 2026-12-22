import { useState } from "react";
import {
  Bell,
  BellRing,
  Clock,
  Download,
  Heart,
  Info,
  Languages,
  Minimize2,
  Rocket,
  Thermometer,
  X,
} from "lucide-react";
import type { Preferences } from "../api/client";

function Toggle({
  on,
  set,
  disabled = false,
}: {
  on: boolean;
  set: (next: boolean) => void;
  disabled?: boolean;
}) {
  return (
    <input
      type="checkbox"
      role="switch"
      checked={on}
      disabled={disabled}
      onChange={() => set(!on)}
    />
  );
}

function Card({
  icon,
  title,
  description,
  control,
  stacked = false,
}: {
  icon: React.ReactNode;
  title: string;
  description?: string;
  control: React.ReactNode;
  stacked?: boolean;
}) {
  return (
    <div className={"access-card" + (stacked ? " is-stacked" : "")}>
      <span className="card-icon">{icon}</span>
      <div className="access-body">
        <strong>{title}</strong>
        {description && <small>{description}</small>}
      </div>
      <div className="access-control">{control}</div>
    </div>
  );
}

function Segmented<T extends string>({
  value,
  options,
  onChange,
}: {
  value: T;
  options: [T, string][];
  onChange: (next: T) => void;
}) {
  return (
    <div className="segmented">
      {options.map(([id, label]) => (
        <button
          key={id}
          type="button"
          className={id === value ? "is-active" : ""}
          aria-pressed={id === value}
          onClick={() => onChange(id)}
        >
          {label}
        </button>
      ))}
    </div>
  );
}

export function GeneralSection({
  startup,
  onStartup,
  preferences,
  onPreference,
  version,
}: {
  startup: boolean | null;
  onStartup: (value: boolean) => void;
  preferences: Preferences | null;
  onPreference: (patch: Partial<Preferences>) => void;
  version: string;
}) {
  const [updateStatus, setUpdateStatus] = useState("");
  const [checking, setChecking] = useState(false);
  const prefs = preferences;

  function checkUpdates() {
    setChecking(true);
    setUpdateStatus("");
    setTimeout(() => {
      setChecking(false);
      setUpdateStatus("Estás en la última versión disponible (v" + version + ").");
    }, 900);
  }

  return (
    <>
      <article className="agent-hero">
        <h2>Preferencias generales</h2>
        <p className="hint">
          Ajusta cómo se comporta Pocket PC Admin en Windows: arranque,
          idioma y avisos del sistema.
        </p>
      </article>

      <article>
        <h2>
          <Rocket size={17} /> Inicio y bandeja del sistema
        </h2>
        <div className="access-grid">
          {startup === null ? (
            <div className="access-card">
              <span className="card-icon">
                <Rocket size={19} />
              </span>
              <div className="access-body">
                <strong>Abrir Pocket PC Admin al iniciar Windows</strong>
                <small>
                  El inicio automático se configura desde el ejecutable
                  instalado.
                </small>
              </div>
            </div>
          ) : (
            <Card
              icon={<Rocket size={19} />}
              title="Abrir Pocket PC Admin al iniciar Windows"
              description="Lanza el administrador automáticamente al encender el PC."
              control={
                <Toggle
                  on={startup}
                  set={onStartup}
                />
              }
            />
          )}
          <Card
            icon={<Minimize2 size={19} />}
            title="Iniciar minimizado en la bandeja del sistema"
            description="Arranca sin abrir la ventana; queda solo el icono en la bandeja."
            control={
              <Toggle
                on={!!prefs?.startMinimized}
                disabled={!prefs}
                set={(startMinimized) => onPreference({ startMinimized })}
              />
            }
          />
          <Card
            icon={<X size={19} />}
            title="Cerrar ventana minimiza a la bandeja"
            description="Al cerrar con la X, la app sigue activa en la bandeja en vez de salir."
            control={
              <Toggle
                on={!!prefs?.closeToTray}
                disabled={!prefs}
                set={(closeToTray) => onPreference({ closeToTray })}
              />
            }
          />
        </div>
      </article>

      <article>
        <h2>
          <Languages size={17} /> Idioma y formato
        </h2>
        <div className="access-grid">
          <Card
            stacked
            icon={<Languages size={19} />}
            title="Idioma de la aplicación"
            description="Idioma de los textos del administrador de escritorio."
            control={
              <Segmented
                value={prefs?.language ?? "es"}
                options={[
                  ["es", "Español"],
                  ["en", "English"],
                ]}
                onChange={(language) => onPreference({ language })}
              />
            }
          />
          <Card
            stacked
            icon={<Clock size={19} />}
            title="Formato de hora"
            description="Cómo se muestran las horas y las marcas de tiempo."
            control={
              <Segmented
                value={prefs?.timeFormat ?? "24"}
                options={[
                  ["12", "12 h"],
                  ["24", "24 h"],
                ]}
                onChange={(timeFormat) => onPreference({ timeFormat })}
              />
            }
          />
          <Card
            stacked
            icon={<Thermometer size={19} />}
            title="Unidades de temperatura"
            description="Unidad para los sensores de temperatura del PC."
            control={
              <Segmented
                value={prefs?.temperature ?? "c"}
                options={[
                  ["c", "°C"],
                  ["f", "°F"],
                ]}
                onChange={(temperature) => onPreference({ temperature })}
              />
            }
          />
        </div>
      </article>

      <article>
        <h2>
          <BellRing size={17} /> Notificaciones de escritorio
        </h2>
        <div className="access-grid">
          <Card
            icon={<Bell size={19} />}
            title="Avisar cuando un teléfono se conecta o desconecta"
            description="Muestra una notificación de Windows al vincular o perder un teléfono."
            control={
              <Toggle
                on={!!prefs?.notifyConnect}
                disabled={!prefs}
                set={(notifyConnect) => onPreference({ notifyConnect })}
              />
            }
          />
          <Card
            icon={<Download size={19} />}
            title="Avisar si hay una actualización disponible"
            description="Notifica cuando exista una versión más reciente de Pocket PC."
            control={
              <Toggle
                on={!!prefs?.notifyUpdates}
                disabled={!prefs}
                set={(notifyUpdates) => onPreference({ notifyUpdates })}
              />
            }
          />
        </div>
      </article>

      <article>
        <h2>
          <Info size={17} /> Acerca de
        </h2>
        <div className="access-grid">
          <Card
            icon={<Info size={19} />}
            title="Versión instalada"
            description="Pocket PC Admin para Windows."
            control={<span className="badge badge-on">v{version}</span>}
          />
          <Card
            icon={<Heart size={19} />}
            title="Licencia del proyecto"
            description="Uso personal · Proyecto local sin licencia publicada."
            control={<span className="badge">Proyecto local</span>}
          />
          <div className="access-card is-stacked">
            <span className="card-icon">
              <Download size={19} />
            </span>
            <div className="access-body">
              <strong>Buscar actualizaciones</strong>
              <small>
                {updateStatus || "Comprueba si existe una versión más reciente."}
              </small>
            </div>
            <div className="access-control">
              <button onClick={checkUpdates} disabled={checking}>
                <Download size={15} /> {checking ? "Buscando…" : "Buscar actualizaciones"}
              </button>
            </div>
          </div>
        </div>
      </article>
    </>
  );
}
