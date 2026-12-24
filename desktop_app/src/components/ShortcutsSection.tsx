import { useRef, useState } from "react";
import { FolderOpen, Pencil, Play, Trash2 } from "lucide-react";
import { request } from "../api/client";
export type Shortcut = {
  id?: string;
  name: string;
  path: string;
  type?: string;
  color?: string;
  icon?: string;
};
const palette = [
  "#1d4ed8",
  "#0f766e",
  "#7e22ce",
  "#be185d",
  "#b45309",
  "#be123c",
  "#4338ca",
  "#475569",
];
const empty = { name: "", path: "", color: "", icon: "" };
export function ShortcutsSection({
  apps,
  reload,
  onDelete,
  onRun,
  onBrowse,
}: {
  apps: Shortcut[];
  reload: () => Promise<void>;
  onDelete: (id: string) => Promise<void>;
  onRun: (id: string) => Promise<void>;
  onBrowse: () => Promise<string>;
}) {
  const [draft, setDraft] = useState<Shortcut>(empty);
  const [busy, setBusy] = useState(false);
  const [programs, setPrograms] = useState<Shortcut[]>([]);
  const [query, setQuery] = useState("");
  const [notice, setNotice] = useState("");
  const [loading, setLoading] = useState(false);
  const picker = useRef<HTMLDialogElement>(null);
  const form = useRef<HTMLElement>(null);
  const patch = (fields: Partial<Shortcut>) =>
    setDraft((d) => ({ ...d, ...fields }));
  async function choose() {
    setQuery("");
    setPrograms([]);
    setNotice("");
    setLoading(true);
    picker.current?.showModal();
    try {
      setPrograms(await request("programs"));
    } catch (e) {
      setNotice(String(e));
    } finally {
      setLoading(false);
    }
  }
  async function save(item: Shortcut) {
    if (busy) return;
    const path = item.path.trim(),
      name = item.name.trim();
    if (!name || !path) return;
    const script = item.type === "script" || /\.(ps1|bat|cmd|py)$/i.test(path);
    if (
      !item.id &&
      script &&
      !window.confirm("¿Autorizar este script en el Lanzador?\n" + path)
    )
      return;
    setBusy(true);
    setNotice("");
    let created = false;
    try {
      if (item.id) await request("editShortcut", { ...item, path, name });
      else {
        const added = await request("add", {
          name,
          path,
          type: script ? "script" : "app",
          script_approved: script,
          color: item.color,
          icon: item.icon,
        });
        created = true;
        if (item.color || item.icon)
          await request("editShortcut", {
            ...added,
            color: item.color,
            icon: item.icon,
          });
      }
      setNotice("Atajo guardado");
      setDraft(empty);
      picker.current?.close();
    } catch (e) {
      if (created) {
        setDraft(empty);
        picker.current?.close();
      }
      setNotice(
        (created ? "Atajo creado. No se guardó su apariencia. " : "") +
          String(e),
      );
    } finally {
      await reload();
      setBusy(false);
    }
  }
  const matches = programs.filter((p) =>
    (p.name + " " + p.path).toLowerCase().includes(query.trim().toLowerCase()),
  );
  return (
    <>
      <article ref={form}>
        <h2>{draft.id ? "Editar atajo" : "Agregar atajo"}</h2>
        <button className="primary" disabled={busy || loading} onClick={choose}>
          Elegir de programas instalados
        </button>
        <form
          className="shortcut-form"
          onSubmit={(e) => {
            e.preventDefault();
            void save(draft);
          }}
        >
          <label>
            Nombre del botón
            <input
              required
              maxLength={64}
              value={draft.name}
              onChange={(e) => patch({ name: e.target.value })}
            />
          </label>
          <label>
            Letra o ícono
            <input
              maxLength={4}
              placeholder={draft.name[0] || "A"}
              value={draft.icon ?? ""}
              onChange={(e) => patch({ icon: e.target.value })}
            />
          </label>
          <label className="wide">
            Programa o archivo
            <div className="path-field">
              <input
                required
                maxLength={260}
                value={draft.path}
                onChange={(e) => patch({ path: e.target.value })}
              />
              <button
                type="button"
                onClick={async () => {
                  const path = await onBrowse();
                  if (path)
                    patch({
                      path,
                      name:
                        draft.name ||
                        path
                          .split(/[\\/]/)
                          .pop()
                          ?.replace(/\.[^.]+$/, "") ||
                        "",
                    });
                }}
              >
                <FolderOpen size={15} />
                Examinar...
              </button>
            </div>
          </label>
          <div className="quick-actions wide" aria-label="Color del atajo">
            {palette.map((color, i) => (
              <button
                type="button"
                aria-label={"Color " + (i + 1)}
                aria-pressed={draft.color === color}
                key={color}
                className="shortcut-swatch"
                style={{ background: color }}
                onClick={() =>
                  patch({ color: draft.color === color ? "" : color })
                }
              />
            ))}
          </div>
          <div className="quick-actions wide">
            <button disabled={busy} className="primary">
              {draft.id ? "Guardar cambios" : "Agregar atajo"}
            </button>
            {draft.id && (
              <button type="button" onClick={() => setDraft(empty)}>
                Cancelar
              </button>
            )}
          </div>
        </form>
        {notice && <p role="status">{notice}</p>}
        <dialog className="picker" ref={picker}>
          <div className="integration-head">
            <h2>Programas instalados</h2>
            <button onClick={() => picker.current?.close()}>Cerrar</button>
          </div>
          <input
            type="search"
            autoFocus
            placeholder="Buscar por nombre o ruta"
            value={query}
            onChange={(e) => setQuery(e.target.value)}
          />
          <p className="hint">
            {notice ||
              (loading
                ? "Consultando programas…"
                : matches.length
                  ? draft.id
                    ? "Selecciona el programa que reemplazará al actual."
                    : "Selecciona un programa para agregarlo."
                  : "Sin resultados.")}
          </p>
          {matches.map((p) => (
            <button
              key={p.path}
              className="pick-row"
              disabled={busy}
              onClick={() => {
                if (draft.id) {
                  patch({ path: p.path });
                  picker.current?.close();
                } else
                  void save({
                    ...draft,
                    name: p.name,
                    path: p.path,
                    type: p.type,
                  });
              }}
            >
              <span>
                <strong>{p.name}</strong>
                <small>{p.path}</small>
              </span>
            </button>
          ))}
        </dialog>
      </article>
      <article>
        <h2>Accesos del lanzador</h2>
        <p className="hint">
          El nombre y la ruta se comparten con el teléfono. El color y el ícono
          se muestran en el escritorio.
        </p>
        <div className="page-list">
          {apps.map((a) => (
            <div className="card shortcut-card" key={a.id}>
              <span
                className="shortcut-avatar"
                style={{
                  background:
                    a.color || palette[a.name.length % palette.length],
                }}
              >
                {a.icon || a.name[0]?.toUpperCase()}
              </span>
              <div className="card-body">
                <strong>{a.name}</strong>
                <small title={a.path}>{a.path}</small>
              </div>
              <div className="card-actions">
                <button
                  className="icon-btn"
                  aria-label={"Probar " + a.name}
                  onClick={() => onRun(a.id!)}
                >
                  <Play size={16} />
                </button>
                <button
                  className="icon-btn"
                  disabled={busy}
                  aria-label={"Editar " + a.name}
                  onClick={() => {
                    setNotice("");
                    setDraft(a);
                    form.current?.scrollIntoView();
                  }}
                >
                  <Pencil size={16} />
                </button>
                <button
                  className="icon-btn danger"
                  disabled={busy}
                  aria-label={"Eliminar " + a.name}
                  onClick={() => {
                    if (window.confirm("¿Eliminar el atajo " + a.name + "?")) {
                      if (draft.id === a.id) setDraft(empty);
                      void onDelete(a.id!);
                    }
                  }}
                >
                  <Trash2 size={16} />
                </button>
              </div>
            </div>
          ))}
        </div>
        {!apps.length && (
          <p className="empty">Agrega tu primer programa arriba.</p>
        )}
      </article>
    </>
  );
}
