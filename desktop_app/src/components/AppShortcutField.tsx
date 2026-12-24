import { useState } from "react";
import { FolderOpen, Play, Plus, Trash2 } from "lucide-react";
import type { Shortcut } from "./ShortcutsSection";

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

export function AppShortcutField({
  title,
  defaultName,
  match,
  apps,
  onAdd,
  onDelete,
  onRun,
  onBrowse,
}: {
  title: string;
  defaultName: string;
  match: string;
  apps: Shortcut[];
  onAdd: (name: string, path: string) => Promise<void>;
  onDelete: (id: string) => Promise<void>;
  onRun: (id: string) => Promise<void>;
  onBrowse: () => Promise<string>;
}) {
  const [name, setName] = useState(defaultName);
  const [path, setPath] = useState("");
  const [expanded, setExpanded] = useState(false);
  const [busy, setBusy] = useState(false);
  const related = apps.filter((app) =>
    app.name.toLowerCase().includes(match.toLowerCase()),
  );

  async function submit(e: React.FormEvent) {
    e.preventDefault();
    if (!name.trim() || !path.trim()) return;
    setBusy(true);
    try {
      await onAdd(name.trim(), path.trim());
      setPath("");
    } finally {
      setBusy(false);
    }
  }

  return (
    <article className="shortcut-config">
      <div className="compact-route">
        <button
          type="button"
          aria-expanded={expanded}
          onClick={() => setExpanded(!expanded)}
        >
          Configurar ruta del ejecutable
        </button>
        <button
          type="button"
          onClick={async () => {
            const picked = await onBrowse();
            if (picked) {
              setPath(picked);
              setExpanded(true);
            }
          }}
        >
          <FolderOpen size={16} /> Examinar...
        </button>
      </div>
      {expanded && (
        <>
          <p className="hint">{title} · acceso desde el teléfono</p>
          {related.length > 0 && (
            <div className="card-grid shortcuts-grid">
              {related.map((app) => (
                <div className="card shortcut-card" key={app.id ?? app.name}>
                  <span
                    className="shortcut-avatar"
                    style={{ background: `hsl(${hue(app.name)} 65% 45%)` }}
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
                      aria-label="Abrir"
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
          )}
          <form className="form-grid" onSubmit={submit}>
            <label className="form-field">
              Nombre del botón
              <input
                value={name}
                onChange={(e) => setName(e.target.value)}
                placeholder={defaultName}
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
              </div>
            </label>
            <button className="primary add-btn" disabled={busy}>
              <Plus size={16} />{" "}
              {busy ? "Agregando…" : "Agregar acceso directo"}
            </button>
          </form>
        </>
      )}
    </article>
  );
}
