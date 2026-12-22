import { useState } from "react";
import { palettes } from "../theme/themeEngine";
import type { Settings } from "../api/client";
type Theme = Settings["theme"];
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
  return (
    <>
      <article>
        <h2>Estilo</h2>
        <div className="flex gap-2 flex-wrap">
          {Object.entries({
            neon: "Neón",
            pastel: "Pastel",
            minimal: "Minimal / Simple",
            custom: "Personalizado",
          }).map(([id, name]) => (
            <button
              key={id}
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
              {name}
            </button>
          ))}
        </div>
        <div className="flex flex-wrap gap-3 mt-4">
          {palettes
            .filter((p) => p[0] === preset)
            .map(([, name, ...values]) => (
              <button
                key={name}
                aria-current={values.join() === colors.join()}
                onClick={() => update((t) => ({ ...t, colors: values }))}
              >
                {values.map((hex) => (
                  <i key={hex} style={{ background: hex }} />
                ))}
                {name}
              </button>
            ))}
        </div>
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
      <article className="preview">
        <h3>VISTA PREVIA</h3>
        <h2>Pocket PC</h2>
        <button className="primary" disabled>
          Conectar
        </button>
      </article>
    </>
  );
}
