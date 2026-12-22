import { useEffect, useState } from "react";
import { ArrowDown, ArrowUp, X } from "lucide-react";
import { request, mediaURL, type Settings, type Stats } from "./api/client";
import { watch } from "./api/websocket";
import { createStore } from "./settingsStore";
import { applyTheme } from "./theme/themeEngine";
import { Sidebar, items } from "./components/Sidebar";
import { TopBar } from "./components/TopBar";
import { Styles } from "./components/Styles";

function Toggle({
  label,
  on,
  set,
  disabled = false,
}: {
  label: string;
  on: boolean;
  set: (next: boolean) => void;
  disabled?: boolean;
}) {
  return (
    <label className="row">
      {label}
      <input
        type="checkbox"
        role="switch"
        checked={on}
        disabled={disabled}
        onChange={() => set(!on)}
      />
    </label>
  );
}
const pages: Record<string, string> = {
  dashboard: "Panel principal",
  launcher: "Lanzador",
  media: "Multimedia",
  energy: "Energía",
  settings: "Ajustes",
};
type Shortcut = { name: string; path: string };
export default function App() {
  const [section, select] = useState("Estilos y Colores");
  const [s, set] = useState<Settings>();
  const [stats, live] = useState<Stats | null>(null);
  const [status, show] = useState("");
  const [error, warn] = useState("");
  const [qr, display] = useState("");
  const [media, background] = useState("");
  const [net, network] = useState<Record<string, string>>({});
  const [ping, latency] = useState<number>();
  const [apps, list] = useState<Shortcut[]>([]);
  const [bundled, available] = useState(false);
  const [starting, waiting] = useState(false);
  const [startup, login] = useState<boolean | null>(null);
  function fail(e: unknown) {
    warn(
      String(e)
        .replace(/^.*Error: /, "")
        .replace("fetch failed", "No se pudo conectar al agente local."),
    );
  }
  const [store] = useState(() =>
    createStore(
      (data) => {
        applyTheme(data);
        set(data);
      },
      show,
      fail,
    ),
  );
  async function refresh() {
    try {
      store.receive(await request("settings"));
      warn("");
    } catch (e) {
      fail(e);
    }
  }
  useEffect(() => {
    refresh();
    request("bundled").then(available).catch(fail);
    request("startup").then(login).catch(fail);
    return watch(
      (event) => {
        live(event);
        if (!event) {
          set(undefined);
          display("");
        }
      },
      store.receive,
      refresh,
    );
  }, []);
  useEffect(() => {
    if (section === "Wi-Fi & Tailscale" || section === "Consola / Agente")
      request("network").then(network).catch(fail);
    if (["Atajos", "Discord", "Steam", "OBS Studio"].includes(section))
      request("apps").then(list).catch(fail);
    if (section === "Ping") {
      const probe = async () => {
        const start = performance.now();
        try {
          await request("ping");
          latency(Math.round(performance.now() - start));
        } catch (e) {
          latency(undefined);
          fail(e);
        }
      };
      probe();
      const id = setInterval(probe, 3000);
      return () => clearInterval(id);
    }
  }, [section, !!stats]);
  useEffect(() => {
    let disposed = false,
      url = "";
    background("");
    const name = s?.background.filename;
    if (name && !s?.theme.oledMode)
      mediaURL("media", name)
        .then((result) => {
          url = result;
          if (disposed) URL.revokeObjectURL(url);
          else background(url);
        })
        .catch(fail);
    return () => {
      disposed = true;
      URL.revokeObjectURL(url);
    };
  }, [s?.background.filename, s?.theme.oledMode]);
  useEffect(() => () => URL.revokeObjectURL(qr), [qr]);
  const showQR = () => mediaURL("qr").then(display).catch(fail);
  const config = (
    <button
      onClick={() =>
        request("config")
          .then((ok) => ok && refresh())
          .catch(fail)
      }
    >
      Elegir config.json
    </button>
  );
  const a = s?.accessibility,
    b = s?.background;
  const flags = {
    "Modo OLED": s?.theme.oledMode,
    "Reducir movimiento": a?.reduceMotion,
    Ping: s?.widgets.showPing,
    "Fondo Multimedia": b ? !!b.filename : undefined,
  };
  const edit = store.edit;
  function panel(s: Settings) {
    const { widgets: w, accessibility: a, background: b } = s;
    function access(
      key: keyof Settings["accessibility"],
      value: boolean | number,
    ) {
      edit((x) => ({
        ...x,
        accessibility: { ...x.accessibility, [key]: value },
      }));
    }
    function widget(key: keyof Settings["widgets"], label: string) {
      return (
        <Toggle
          label={label}
          on={w[key]}
          set={(v) =>
            edit((x) => ({ ...x, widgets: { ...x.widgets, [key]: v } }))
          }
        />
      );
    }
    function savePages(next: string[]) {
      edit((x) => ({ ...x, pages: next }));
    }
    function move(i: number, by: number) {
      const copy = [...s.pages];
      copy.splice(i + by, 0, ...copy.splice(i, 1));
      savePages(copy);
    }
    switch (section) {
      case "Estilos y Colores":
        return (
          <Styles
            theme={s.theme}
            update={(fn) => edit((x) => ({ ...x, theme: fn(x.theme) }))}
          />
        );
      case "Páginas":
        return (
          <article>
            <h2>Orden en el teléfono</h2>
            {[
              ...s.pages,
              ...Object.keys(pages).filter((id) => !s.pages.includes(id)),
            ].map((id, i) => {
              const visible = s.pages.includes(id);
              return (
                <div className="flex items-center gap-2" key={id}>
                  <Toggle
                    label={pages[id]}
                    on={visible}
                    disabled={visible && s.pages.length === 1}
                    set={(on) =>
                      savePages(
                        on ? [...s.pages, id] : s.pages.filter((k) => k !== id),
                      )
                    }
                  />
                  <button
                    aria-label="Subir"
                    disabled={!visible || !i}
                    onClick={() => move(i, -1)}
                  >
                    <ArrowUp size={16} />
                  </button>
                  <button
                    aria-label="Bajar"
                    disabled={i >= s.pages.length - 1}
                    onClick={() => move(i, 1)}
                  >
                    <ArrowDown size={16} />
                  </button>
                </div>
              );
            })}
          </article>
        );
      case "Fondo Multimedia":
        return (
          <article>
            <h2>Imagen, GIF o video</h2>
            {s.theme.oledMode && <p>Desactiva OLED para ver el fondo.</p>}
            <input
              type="file"
              accept=".png,.jpg,.jpeg,.webp,.gif,.mp4,.webm"
              disabled={status === "Guardando…"}
              onChange={async (e) => {
                const file = e.target.files?.[0];
                if (!file) return;
                e.target.value = "";
                try {
                  store.receive(
                    await request("upload", {
                      bytes: await file.arrayBuffer(),
                      name: file.name,
                    }),
                  );
                } catch (e) {
                  fail(e);
                }
              }}
            />
            {(["blur", "opacity"] as const).map((k) => (
              <label className="row" key={k}>
                {k === "blur" ? "Desenfoque" : "Opacidad"} · {b[k]}
                <input
                  type="range"
                  min="0"
                  max={k === "blur" ? 30 : 1}
                  step={k === "blur" ? 1 : 0.01}
                  value={b[k]}
                  onChange={(e) => {
                    const value = +e.target.value;
                    edit((x) => ({
                      ...x,
                      background: { ...x.background, [k]: value },
                    }));
                  }}
                />
              </label>
            ))}
            <button
              disabled={!b.filename || status === "Guardando…"}
              onClick={() => request("remove").then(store.receive).catch(fail)}
            >
              Quitar fondo
            </button>
          </article>
        );
      case "Hardware en vivo":
        return (
          <article>
            {widget("showCpu", "CPU · " + (stats?.cpu ?? "—") + " %")}
            {widget(
              "showRam",
              "RAM · " + (stats?.ram?.porcentaje ?? "—") + " %",
            )}
            {widget("showThreads", "Hilos · " + (stats?.hilos_activos ?? "—"))}
            {widget(
              "showDisk",
              "Disco · " + (stats?.disco?.porcentaje ?? "—") + " %",
            )}
          </article>
        );
      case "Ping":
        return (
          <article>
            <h2>{ping ?? "—"} ms</h2>
            <p>Tiempo de ida y vuelta al agente local, cada 3 segundos.</p>
            {widget("showPing", "Mostrar ping en el teléfono")}
          </article>
        );
      case "Modo OLED":
        return (
          <article>
            <Toggle
              label="Fondo negro puro"
              on={s.theme.oledMode}
              set={(oledMode) =>
                edit((x) => ({ ...x, theme: { ...x.theme, oledMode } }))
              }
            />
          </article>
        );
      case "Pantalla / Accesibilidad":
        return (
          <article>
            <label className="row">
              Texto del teléfono · {Math.round(a.textScale * 100)} %
              <input
                type="range"
                min=".5"
                max="2"
                step=".05"
                value={a.textScale}
                onChange={(e) => access("textScale", +e.target.value)}
              />
            </label>
            <Toggle
              label="Alto contraste"
              on={a.highContrast}
              set={(v) => access("highContrast", v)}
            />
            <Toggle
              label="Vibración"
              on={a.haptics}
              set={(v) => access("haptics", v)}
            />
          </article>
        );
      case "Reducir movimiento":
        return (
          <article>
            <Toggle
              label="Reducir movimiento en el teléfono"
              on={a.reduceMotion}
              set={(v) => access("reduceMotion", v)}
            />
          </article>
        );
      case "Carpeta de scripts":
        return (
          <article>
            <h2>pc_agent / scripts</h2>
            <button onClick={() => request("scripts").catch(fail)}>
              Abrir en el Explorador
            </button>
          </article>
        );
      case "Conexión del teléfono":
        return (
          <article>
            <h2>Conexiones móviles activas · {stats?.phones ?? "—"}</h2>
            <button onClick={showQR}>Mostrar QR</button>
          </article>
        );
      case "Consola / Agente":
      case "Wi-Fi & Tailscale":
        return (
          <article>
            <h2>{stats ? "Agente conectado" : "Sin conexión"}</h2>
            <p>
              IPv4 local　{net.local_ipv4 ?? "—"}　·　Puerto {net.port ?? "—"}
            </p>
            <p>Tailscale　{net.tailscale_ipv4 ?? "Sin detectar"}</p>
            <button
              onClick={() => request("network").then(network).catch(fail)}
            >
              Actualizar red
            </button>
          </article>
        );
      case "General":
        return (
          <article>
            {startup === null ? (
              "El inicio automático se configura desde el ejecutable instalado."
            ) : (
              <Toggle
                label="Abrir Pocket PC Admin al iniciar Windows"
                on={startup}
                set={(v) => request("startup", v).then(login).catch(fail)}
              />
            )}
          </article>
        );
      case "Avanzado":
        return (
          <article>
            <h2>Configuración local</h2>
            {config}
            <button onClick={refresh}>Sincronizar ahora</button>
          </article>
        );
      case "Webhooks":
        return <article>Esta versión del agente no admite webhooks.</article>;
      default:
        return (
          <article>
            <h2>Accesos del lanzador</h2>
            {section !== "Atajos" && (
              <p>
                Agrega el ejecutable de {section} para abrirlo desde el
                teléfono. El agente no admite controles internos de esta
                aplicación.
              </p>
            )}
            {apps
              .filter(
                (app) =>
                  section === "Atajos" ||
                  app.name
                    .toLowerCase()
                    .includes(section.split(" ")[0].toLowerCase()),
              )
              .map((app) => (
                <p key={app.name}>
                  {app.name} · {app.path}
                </p>
              ))}
            <form
              key={section}
              onSubmit={async (e) => {
                e.preventDefault();
                const form = e.currentTarget;
                try {
                  await request("add", Object.fromEntries(new FormData(form)));
                  list(await request("apps"));
                  form.reset();
                } catch (e) {
                  fail(e);
                }
              }}
            >
              <input
                required
                name="name"
                placeholder="Nombre"
                defaultValue={section === "Atajos" ? "" : section}
              />
              <input
                required
                name="path"
                placeholder="Ruta del ejecutable .exe"
              />
              <button>Agregar atajo</button>
            </form>
          </article>
        );
    }
  }
  return (
    <>
      <TopBar connected={!!stats} phones={stats?.phones} qr={showQR} />
      <div className="layout">
        <Sidebar active={section} select={select} flags={flags} />
        <main key={section}>
          {media && (
            <div
              className="wall"
              style={{ opacity: b?.opacity, filter: "blur(" + b?.blur + "px)" }}
            >
              {b?.type === "video" ? (
                <video src={media} autoPlay={!a?.reduceMotion} muted loop />
              ) : (
                <img src={media} />
              )}
            </div>
          )}
          <section>
            {error && (
              <div role="alert">
                {error}
                <button onClick={() => warn("")}>
                  <X size={16} />
                </button>
              </div>
            )}
            <div className="heading">
              <h3>{items.find((i) => i[1] === section)?.[0]}</h3>
              <h1>{section}</h1>
              <small>{status}</small>
            </div>
            {s ? (
              panel(s)
            ) : (
              <article>
                <h2>Conecta el agente local</h2>
                <p>
                  El agente local no responde. Inicia PocketPCAgent.exe o
                  selecciona el config.json del agente que ya está abierto.
                </p>
                {config}
                <button
                  disabled={starting}
                  onClick={() => request("retry").then(refresh).catch(fail)}
                >
                  Reintentar
                </button>
                {bundled && (
                  <button
                    className="primary"
                    disabled={starting}
                    onClick={() => {
                      waiting(true);
                      warn("");
                      request("launch")
                        .then(refresh)
                        .catch(fail)
                        .finally(() => waiting(false));
                    }}
                  >
                    {starting ? "Iniciando…" : "Iniciar agente incluido"}
                  </button>
                )}
              </article>
            )}
          </section>
        </main>
      </div>
      {qr && (
        <dialog
          ref={(d) => {
            if (d && !d.open) d.showModal();
          }}
          onClose={() => display("")}
        >
          <h2>Vincular teléfono</h2>
          <img src={qr} alt="QR privado de conexión" />
          <p>Este código contiene tu token. No lo compartas.</p>
          <button onClick={() => display("")}>Cerrar</button>
        </dialog>
      )}
    </>
  );
}
