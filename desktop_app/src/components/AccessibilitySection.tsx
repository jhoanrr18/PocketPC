import {
  Contrast,
  LayoutGrid,
  Lightbulb,
  ShieldAlert,
  Smartphone,
  Type,
  Vibrate,
  Volume2,
  Wind,
} from "lucide-react";
import type { Settings } from "../api/client";

type Accessibility = Settings["accessibility"];
type Patch = Partial<Accessibility>;

function Toggle({
  on,
  set,
}: {
  on: boolean;
  set: (next: boolean) => void;
}) {
  return (
    <input
      type="checkbox"
      role="switch"
      checked={on}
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

export function AccessibilitySection({
  value,
  onChange,
}: {
  value: Accessibility;
  onChange: (patch: Patch) => void;
}) {
  return (
    <>
      <article className="agent-hero">
        <h2>Pantalla y accesibilidad</h2>
        <p className="hint">
          Ajusta cómo se ve y se siente la app móvil. Estos cambios se guardan
          y se sincronizan con el teléfono.
        </p>
      </article>

      <article>
        <h2>Apariencia</h2>
        <div className="access-grid">
          <Card
            icon={<Type size={19} />}
            title="Texto del teléfono"
            description={Math.round(value.textScale * 100) + " %"}
            control={
              <input
                type="range"
                min=".5"
                max="2"
                step=".05"
                value={value.textScale}
                aria-label="Tamaño del texto"
                onChange={(e) => onChange({ textScale: +e.target.value })}
              />
            }
          />
          <Card
            icon={<Contrast size={19} />}
            title="Alto contraste"
            description="Bordes y textos más definidos en el teléfono."
            control={
              <Toggle
                on={value.highContrast}
                set={(highContrast) => onChange({ highContrast })}
              />
            }
          />
          <Card
            icon={<Vibrate size={19} />}
            title="Vibración"
            description="Respuesta háptica al pulsar botones."
            control={
              <Toggle
                on={value.haptics}
                set={(haptics) => onChange({ haptics })}
              />
            }
          />
          <Card
            icon={<Wind size={19} />}
            title="Reducir movimiento"
            description="Desactiva las animaciones en la app móvil."
            control={
              <Toggle
                on={value.reduceMotion}
                set={(reduceMotion) => onChange({ reduceMotion })}
              />
            }
          />
        </div>
      </article>

      <article>
        <h2>Control del dispositivo</h2>
        <div className="access-grid">
          <Card
            icon={<Lightbulb size={19} />}
            title="Mantener pantalla encendida"
            description="Evita que el celular se bloquee mientras controlas el PC."
            control={
              <Toggle
                on={value.keepScreenOn}
                set={(keepScreenOn) => onChange({ keepScreenOn })}
              />
            }
          />
          <Card
            icon={<ShieldAlert size={19} />}
            title="Confirmar antes de apagar o reiniciar"
            description="Interruptor de seguridad: pide confirmación antes de apagar/reiniciar el PC."
            control={
              <Toggle
                on={value.confirmPower}
                set={(confirmPower) => onChange({ confirmPower })}
              />
            }
          />
          <Card
            icon={<Volume2 size={19} />}
            title="Sonido de clic"
            description="Feedback sonoro al pulsar botones en el teléfono."
            control={
              <Toggle
                on={value.clickSound}
                set={(clickSound) => onChange({ clickSound })}
              />
            }
          />
        </div>
      </article>

      <article>
        <h2>Disposición</h2>
        <div className="access-grid">
          <Card
            stacked
            icon={<Smartphone size={19} />}
            title="Orientación de pantalla"
            description="Cómo se gira la app móvil al mover el teléfono."
            control={
              <Segmented
                value={value.orientation}
                options={[
                  ["auto", "Automática"],
                  ["portrait", "Vertical"],
                  ["landscape", "Horizontal"],
                ]}
                onChange={(orientation) => onChange({ orientation })}
              />
            }
          />
          <Card
            stacked
            icon={<LayoutGrid size={19} />}
            title="Tamaño de botones / Densidad táctil"
            description="Compacto para más controles, grande para pulsar más fácil."
            control={
              <Segmented
                value={value.touchDensity}
                options={[
                  ["compact", "Compacto"],
                  ["normal", "Normal"],
                  ["large", "Grande"],
                ]}
                onChange={(touchDensity) => onChange({ touchDensity })}
              />
            }
          />
        </div>
      </article>
    </>
  );
}
