import { useState } from "react";
import {
  PanelsTopLeft,
  Zap,
  Palette,
  Image,
  Cpu,
  AudioLines,
  Music2,
  Terminal,
  MessagesSquare,
  Gamepad2,
  Video,
  Scaling,
  Smartphone,
  Settings2,
  SlidersHorizontal,
  Search,
} from "lucide-react";
import logoUrl from "../assets/logo.png";
export const items = [
  ["DISEÑO", "Páginas", PanelsTopLeft],
  ["DISEÑO", "Atajos", Zap],
  ["DISEÑO", "Estilos y Colores", Palette],
  ["DISEÑO", "Fondo Multimedia", Image],
  ["WIDGETS Y DATOS", "Hardware en vivo", Cpu],
  ["WIDGETS Y DATOS", "Música en vivo", Music2],
  ["VOZ", "Voz / Asistente", AudioLines],
  ["CONEXIONES", "Consola / Agente", Terminal],
  ["CONEXIONES", "Discord", MessagesSquare],
  ["CONEXIONES", "Steam", Gamepad2],
  ["CONEXIONES", "OBS Studio", Video],
  ["DISPOSITIVO", "Pantalla / Accesibilidad", Scaling],
  ["SISTEMA", "Conexión del teléfono", Smartphone],
  ["TODAS LAS SECCIONES", "General", Settings2],
  ["TODAS LAS SECCIONES", "Avanzado", SlidersHorizontal],
] as const;
const normalize = (s: string) =>
  s.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase();
export function Sidebar({
  active,
  select,
  flags,
}: {
  active: string;
  select: (s: string) => void;
  flags: Record<string, boolean | undefined>;
}) {
  const [query, set] = useState("");
  const rows = items.filter(([group, title]) =>
    normalize(group + " " + title).includes(normalize(query.trim())),
  );
  return (
    <aside>
      <div className="sidebar-brand">
        <img src={logoUrl} alt="Pocket PC" />
        <div>
          <strong>Pocket PC</strong>
          <small>Centro de control</small>
        </div>
      </div>
      <label className="search">
        <Search size={17} />
        <input
          type="search"
          placeholder="Filtrar ajustes"
          value={query}
          onChange={(e) => set(e.target.value)}
        />
      </label>
      <nav>
        {!rows.length && <p>Sin coincidencias</p>}
        {rows.map(([group, name, Icon], i) => (
          <div key={name}>
            {rows[i - 1]?.[0] !== group && <h3>{group}</h3>}
            <button
              className="nav"
              aria-current={name === active}
              onClick={() => select(name)}
            >
              <Icon size={17} />
              {name}
              {flags[name] !== undefined && (
                <small>{flags[name] ? "Activado" : "Desactivado"}</small>
              )}
            </button>
          </div>
        ))}
      </nav>
    </aside>
  );
}
