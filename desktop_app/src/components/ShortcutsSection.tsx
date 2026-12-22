import { useState } from "react";
import { FolderOpen, Play, Plus, Trash2, Zap } from "lucide-react";

export type Shortcut = {
  id?: string;
  name: string;
  path: string;
  type?: string;
};

function hue(name: string) {
  let sum = 0;
  for (const char of name) sum = (sum + char.charCodeAt(0)) % 360;
  return sum;
}

function shortPath(path: string) {
  if (path.length <= 34) return path;
  const file = path.split(/[\\/]/).pop() ?? path;
  return "…\\" + file;
}

export function ShortcutsSection({
  apps,
  onAdd,
  onDelete,
  onRun,
  onBrowse,
}: {
  apps: Shortcut[];
  onAdd: (name: string, path: string) => Promise<void>;
  onDelete: (id: string) => Promise<void>;
  onRun: (id: string) => Promise<void>;
  onBrowse: () => Promise<string>;
}) {
  const [name, setName] = useState("");
  const [path, setPath] = useState("");
  const [busy, setBusy] = useState(false);

  async function submit(e: React.FormEvent) {
    e.preventDefault();
    if (!name.trim() || !path.trim()) return;
    setBusy(true);
    try {
      await onAdd(name.trim(), path.trim());
      setName("");
      setPath("");
    } finally {
      setBusy(false);
    }
  }

  return (
    <>
      <article>
        <h2>Accesos del lanzador</h2>
        <p className="hint">
          Crea botones de acceso rápido para abrir programas o archivos en tu PC
          con un toque desde el teléfono.
        </p>
        {apps.length ? (
          <div className="card-grid shortcuts-grid">
            {apps.map((app) => (
              <div className="card shortcut-card" key={app.id ?? app.name}>
                <span
                  className="shortcut-avatar"
                  style={{
                    background: `hsl(${hue(app.name)} 65% 45%)`,
                  }}
                >
                  {app.name.slice(0, 1).toUpperCase()}
                </span>
                <div className="card-body">
                  <strong>{app.name}</strong>
                  <small title={app.path}>{shortPath(app.path)}</small>
                </div>
                <div className="card-actions">
                  <button
                    className="icon-btn"
                    aria-label="Probar"
                    title="Probar / ejecutar"
                    onClick={() => onRun(app.id!)}
                  >
                    <Play size={16} />
                  </button>
                  <button
                    className="icon-btn danger"
                    aria-label="Eliminar"
                    title="Eliminar atajo"
                    onClick={() => onDelete(app.id!)}
                  >
                    <Trash2 size={16} />
                  </button>
                </div>
              </div>
            ))}
          </div>
        ) : (
          <p className="empty">
            <Zap size={16} /> Todavía no tienes atajos. Agrega el primero abajo.
          </p>
        )}
      </article>
      <article>
        <h2>Agregar atajo</h2>
        <form className="form-grid" onSubmit={submit}>
          <label className="form-field">
            Nombre del botón
            <input
              value={name}
              onChange={(e) => setName(e.target.value)}
              placeholder="Ej. Photoshop"
              required
            />
          </label>
          <label className="form-field">
            Ruta del programa (.exe)
            <div className="path-field">
              <input
                value={path}
                onChange={(e) => setPath(e.target.value)}
                placeholder="C:\\Program Files\\...\\app.exe"
                required
              />
              <button
                type="button"
                className="browse-btn"
                onClick={async () => {
                  const picked = await onBrowse();
                  if (picked) setPath(picked);
                }}
              >
                <FolderOpen size={16} /> Examinar…
              </button>
            </div>
          </label>
          <button className="primary add-btn" disabled={busy}>
            <Plus size={16} /> {busy ? "Agregando…" : "Agregar atajo"}
          </button>
        </form>
      </article>
    </>
  );
}
