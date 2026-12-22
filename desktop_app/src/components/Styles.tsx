import { useState } from "react";
import { Check, Cpu, Moon } from "lucide-react";
import { palettes } from "../theme/themeEngine";
import type { Settings } from "../api/client";
type Theme = Settings["theme"];

const presetMeta = [
  ["neon", "Neón", "Contraste brillante y vibrante"],
  ["pastel", "Pastel", "Tonos suaves y claros"],
  ["minimal", "Minimal / Simple", "Limpio, sobrio y funcional"],
  ["custom", "Personalizado", "Define tus propios colores"],
] as const;

function ColorField({
  label,
  color,
  set,
}: {
  label: string;
  color: string;
  set: (hex: string) => void;
}) {
  const [draft, change] = useState<string | null>(null);
  return (
    <label className="field">
      {label}
      <div className="flex gap-2 items-center">
        <input
          type="color"
          value={color}
          onChange={(e) => set(e.target.value.toUpperCase())}
        />
        <input
          aria-label={label + " HEX"}
          value={draft ?? color}
          maxLength={7}
          onBlur={() => change(null)}
          onChange={(e) => {
            const hex = e.target.value.toUpperCase();
            change(hex);
            if (/^#?[A-F0-9]{6}$/.test(hex)) set("#" + hex.replace("#", ""));
          }}
        />
      </div>
    </label>
  );
}

export function Styles({
  theme,
  update,
}: {
  theme: Theme;
  update: (fn: (t: Theme) => Theme) => void;
}) {
  const preset = theme.preset === "simple" ? "minimal" : theme.preset;
  const colors = theme.colors.slice();
  if (colors.length === 2) colors.push(colors[1]);
  const presetThemes = palettes.filter((p) => p[0] === preset);

  function gradient(id: string) {
    const found = palettes.find((entry) => entry[0] === id);
    return found
      ? `linear-gradient(135deg, ${found[2]}, ${found[3]}, ${found[4]})`
      : `linear-gradient(135deg, ${colors[0]}, ${colors[1]}, ${colors[2]})`;
  }

  return (
    <>
      <article>
        <h2>Estilo</h2>
        <p className="hint">Elige la familia de colores de toda la interfaz.</p>
        <div className="preset-grid">
          {presetMeta.map(([id, name, desc]) => (
            <button
              key={id}
              className={"preset-card" + (id === preset ? " is-active" : "")}
              aria-current={id === preset}
              onClick={() =>
                update((t) => ({
                  ...t,
                  preset: id,
                  colors:
                    palettes.find((p) => p[0] === id)?.slice(2) ?? t.colors,
                }))
              }
            >
              <span
                className="preset-swatch"
                style={{ background: gradient(id) }}
              />
              <strong>{name}</strong>
              <small>{desc}</small>
              {id === preset && <Check className="preset-check" size={15} />}
            </button>
          ))}
        </div>
      </article>
      <article>
        <h2>Temas</h2>
        {presetThemes.length ? (
          <div className="card-grid theme-grid">
            {presetThemes.map(([, name, ...values]) => {
              const active = values.join() === colors.join();
              return (
                <button
                  key={name}
                  className={"theme-card" + (active ? " is-active" : "")}
                  aria-current={active}
                  onClick={() => update((t) => ({ ...t, colors: values }))}
                >
                  <span
                    className="theme-swatch"
                    style={{
                      background: `linear-gradient(135deg, ${values[0]}, ${values[1]})`,
                    }}
                  />
                  <strong>{name}</strong>
                  <span className="theme-dots">
                    {values.map((hex) => (
                      <i key={hex} style={{ background: hex }} />
                    ))}
                  </span>
                </button>
              );
            })}
          </div>
        ) : (
          <p className="hint">
            El estilo Personalizado usa los colores que elijas abajo.
          </p>
        )}
      </article>
      <article>
        <h2>Colores</h2>
        <div className="flex gap-5 flex-wrap">
          {["Botones", "Letras y contornos", "Relleno y fondo"].map(
            (label, i) => (
              <ColorField
                key={label}
                label={label}
                color={colors[i]}
                set={(hex) =>
                  update((t) => {
                    const values = t.colors.slice();
                    values[i] = hex;
                    return { ...t, colors: values };
                  })
                }
              />
            ),
          )}
        </div>
      </article>
      <article>
        <h2>Pantalla OLED</h2>
        <label className="oled-row">
          <span className="oled-info">
            <span className="card-icon">
              <Moon size={18} />
            </span>
            <span className="oled-text">
              <strong>Modo OLED</strong>
              <small>Fondo negro puro #000000</small>
            </span>
          </span>
          <input
            type="checkbox"
            role="switch"
            checked={theme.oledMode}
            onChange={() => update((t) => ({ ...t, oledMode: !t.oledMode }))}
          />
        </label>
        <p className="hint">
          Ahorra batería y mejora el contraste en pantallas OLED/AMOLED del
          teléfono.
        </p>
      </article>
      <article className="preview">
        <h3>VISTA PREVIA</h3>
        <div className={"phone" + (theme.oledMode ? " is-oled" : "")}>
          <div className="phone-bar">
            <span className="phone-dot" />
            <strong>Pocket PC</strong>
            <span className="phone-status">97 %</span>
          </div>
          <div className="phone-card">
            <span className="phone-card-head">
              <Cpu size={15} /> CPU
            </span>
            <strong className="phone-metric">37 %</strong>
            <div className="phone-meter">
              <i style={{ width: "37%" }} />
            </div>
          </div>
          <div className="phone-widgets">
            <div className="phone-widget">
              RAM<b>42 %</b>
            </div>
            <div className="phone-widget">
              Temp<b>58°</b>
            </div>
          </div>
          <button className="primary phone-cta" disabled>
            Conectar
          </button>
        </div>
      </article>
    </>
  );
}
