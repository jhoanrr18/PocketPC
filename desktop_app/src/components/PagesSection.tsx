import { useEffect, useRef, useState } from "react";
import {
  ArrowDown,
  ArrowUp,
  BatteryCharging,
  Gauge,
  Play,
  Rocket,
  Settings2,
  Gamepad2,
  Video,
  Headphones,
  Terminal,
  Mic,
  Trash2,
  type LucideIcon,
} from "lucide-react";
import { request } from "../api/client";

const meta: Record<string, [string, string, LucideIcon]> = {
  dashboard: ["Panel principal", "CPU, memoria y disco", Gauge],
  launcher: ["Lanzador", "Programas y accesos rápidos", Rocket],
  media: ["Multimedia", "Reproducción y volumen", Play],
  energy: ["Energía", "Suspensión y apagado", BatteryCharging],
  settings: ["Ajustes", "Apariencia y preferencias", Settings2],
  steam: ["Steam", "Juegos instalados y acceso rápido", Gamepad2],
  obs: ["OBS Studio", "Escenas, grabación y transmisión", Video],
  discord: ["Discord", "Estado rápido y controles", Headphones],
  console: ["Consola / Agente", "Estado de red y comandos rápidos", Terminal],
  voice: ["Voz / Asistente IA", "Chat, historial y micrófono", Mic],
};
export function PagesSection({
  pages,
  allIds,
  savePages,
}: {
  pages: string[];
  allIds: string[];
  savePages: (ids: string[]) => void;
}) {
  const modal = useRef<HTMLDialogElement>(null);
  const [active, setActive] = useState(pages);
  const [rows, setRows] = useState<string[]>([]);
  const [busy, setBusy] = useState(true);
  const [error, setError] = useState("");
  const base = (ids: string[]) => ids.filter((id) => allIds.includes(id));
  useEffect(() => {
    let live = true;
    request("pageLayout")
      .then((saved: string[] | null) => {
        if (!live) return;
        const ids = saved ?? pages;
        setActive(ids);
        const order: unknown = JSON.parse(
          localStorage.getItem("pageOrder") ?? "null",
        );
        const known = Array.isArray(order)
          ? order.filter(
              (id) => typeof id === "string" && Object.hasOwn(meta, id),
            )
          : allIds;
        // Keep disabled rows in place when revisiting this screen. The active
        // list from config.json remains authoritative if it changed externally.
        const sameOrder =
          known.filter((id) => ids.includes(id)).join() === ids.join();
        setRows([
          ...new Set<string>(
            sameOrder ? [...known, ...ids] : [...ids, ...known],
          ),
        ]);
      })
      .catch((e) => {
        if (live) {
          setError(String(e));
          setRows(allIds);
        }
      })
      .finally(() => {
        if (live) setBusy(false);
      });
    return () => {
      live = false;
    };
  }, []);
  async function apply(order: string[], enabled: string[]) {
    const next = order.filter((id) => enabled.includes(id));
    if (!next.length) {
      setError("Mantén al menos una página activa.");
      return;
    }
    setBusy(true);
    setError("");
    try {
      await request("pageLayout", next);
      setRows(order);
      setActive(next);
      localStorage.setItem("pageOrder", JSON.stringify(order));
      const compatible = base(next);
      if (compatible.length && compatible.join() !== pages.join())
        savePages(compatible);
      modal.current?.close();
    } catch (e) {
      setError(String(e));
    } finally {
      setBusy(false);
    }
  }
  function move(i: number, dir: number) {
    const ordered = [...rows];
    ordered.splice(i + dir, 0, ...ordered.splice(i, 1));
    void apply(ordered, active);
  }
  const available = Object.keys(meta).filter((id) => !rows.includes(id));
  return (
    <article>
      <div className="integration-head">
        <h2>Orden en el teléfono</h2>
        <button
          className="primary"
          disabled={busy || !available.length}
          onClick={() => modal.current?.showModal()}
        >
          + Agregar página
        </button>
      </div>
      <p className="hint">
        El orden se guarda en config.json. El teléfono actual admite las cinco
        páginas base y mantiene Ajustes al final. Los módulos opcionales quedan
        preparados para una versión compatible.
      </p>
      {!base(active).length && (
        <p role="status">
          El teléfono conserva su última selección de páginas base.
        </p>
      )}
      {error && <p role="alert">{error}</p>}
      <div className="page-list">
        {rows.map((id, i) => {
          const [title, detail, Icon] = meta[id];
          const on = active.includes(id);
          return (
            <div key={id} className="card page-card">
              <span className="card-icon">
                <Icon size={19} />
              </span>
              <div className="card-body">
                <strong>{title}</strong>
                <small>{detail}</small>
              </div>
              <div className="card-actions">
                <label className="switch">
                  <input
                    type="checkbox"
                    role="switch"
                    aria-label={title}
                    checked={on}
                    disabled={busy || (on && active.length === 1)}
                    onChange={() =>
                      void apply(
                        rows,
                        on ? active.filter((v) => v !== id) : [...active, id],
                      )
                    }
                  />
                </label>
                <button
                  className="icon-btn"
                  aria-label={"Subir " + title}
                  disabled={busy || !i}
                  onClick={() => move(i, -1)}
                >
                  <ArrowUp size={16} />
                </button>
                <button
                  className="icon-btn"
                  aria-label={"Bajar " + title}
                  disabled={busy || i === rows.length - 1}
                  onClick={() => move(i, 1)}
                >
                  <ArrowDown size={16} />
                </button>
                <button
                  className="icon-btn danger"
                  aria-label={"Quitar " + title}
                  disabled={busy || (on && active.length === 1)}
                  onClick={() =>
                    void apply(
                      rows.filter((v) => v !== id),
                      active,
                    )
                  }
                >
                  <Trash2 size={16} />
                </button>
              </div>
            </div>
          );
        })}
      </div>
      <dialog ref={modal} className="picker">
        <div className="integration-head">
          <h2>Agregar página</h2>
          <button onClick={() => modal.current?.close()}>Cerrar</button>
        </div>
        {error && <p role="alert">{error}</p>}
        {available.map((id) => {
          const [title, detail, Icon] = meta[id];
          return (
            <button
              className="pick-row"
              key={id}
              disabled={busy}
              onClick={() => void apply([...rows, id], [...active, id])}
            >
              <Icon size={19} />
              <span>
                <strong>{title}</strong>
                <small>{detail}</small>
              </span>
            </button>
          );
        })}
      </dialog>
    </article>
  );
}
