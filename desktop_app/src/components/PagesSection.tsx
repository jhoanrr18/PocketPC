import {
  ArrowDown,
  ArrowUp,
  BatteryCharging,
  Gauge,
  GripVertical,
  Play,
  Rocket,
  Settings2,
  type LucideIcon,
} from "lucide-react";

const pageMeta: Record<
  string,
  { label: string; description: string; icon: LucideIcon }
> = {
  dashboard: {
    label: "Panel principal",
    description: "Resumen con CPU, RAM, disco y estado del PC en vivo.",
    icon: Gauge,
  },
  launcher: {
    label: "Lanzador",
    description: "Botones para abrir tus programas y archivos del PC.",
    icon: Rocket,
  },
  media: {
    label: "Multimedia",
    description: "Reproducción, volumen y controles de medios del PC.",
    icon: Play,
  },
  energy: {
    label: "Energía",
    description: "Suspensión, apagado y planes de energía del equipo.",
    icon: BatteryCharging,
  },
  settings: {
    label: "Ajustes",
    description: "Tema, apariencia y preferencias del teléfono.",
    icon: Settings2,
  },
};

export function PagesSection({
  pages,
  allIds,
  savePages,
}: {
  pages: string[];
  allIds: string[];
  savePages: (next: string[]) => void;
}) {
  const rows = [...pages, ...allIds.filter((id) => !pages.includes(id))];
  function move(at: number, by: number) {
    const copy = [...pages];
    copy.splice(at + by, 0, ...copy.splice(at, 1));
    savePages(copy);
  }
  return (
    <article>
      <h2>Orden en el teléfono</h2>
      <p className="hint">
        Activa las páginas que quieras ver y ordénalas con las flechas. En tu
        teléfono aparecerán en este mismo orden.
      </p>
      <div className="card-grid">
        {rows.map((id, i) => {
          const meta = pageMeta[id];
          const Icon = meta?.icon ?? Settings2;
          const visible = pages.includes(id);
          const position = pages.indexOf(id);
          return (
            <div
              className={"card page-card" + (visible ? "" : " is-off")}
              key={id}
            >
              <span className="card-handle" aria-hidden="true">
                <GripVertical size={16} />
              </span>
              <span className="card-icon">
                <Icon size={20} />
              </span>
              <div className="card-body">
                <strong>{meta?.label ?? id}</strong>
                <small>{meta?.description}</small>
              </div>
              {visible && <span className="card-position">{position + 1}</span>}
              <div className="card-actions">
                <label className="switch" title={visible ? "Ocultar" : "Mostrar"}>
                  <input
                    type="checkbox"
                    role="switch"
                    checked={visible}
                    disabled={visible && pages.length === 1}
                    onChange={(e) =>
                      savePages(
                        e.target.checked
                          ? [...pages, id]
                          : pages.filter((k) => k !== id),
                      )
                    }
                  />
                </label>
                <button
                  className="icon-btn"
                  aria-label="Subir"
                  disabled={!visible || position <= 0}
                  onClick={() => move(position, -1)}
                >
                  <ArrowUp size={16} />
                </button>
                <button
                  className="icon-btn"
                  aria-label="Bajar"
                  disabled={!visible || position >= pages.length - 1}
                  onClick={() => move(position, 1)}
                >
                  <ArrowDown size={16} />
                </button>
              </div>
            </div>
          );
        })}
      </div>
    </article>
  );
}
