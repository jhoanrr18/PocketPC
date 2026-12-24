import { useEffect, useRef, useState } from "react";
import { request, mediaURL, type MediaInfo, type Preferences, type SecurityInfo, type Settings, type Stats } from "./api/client";
import { watch } from "./api/websocket";
import { createStore } from "./settingsStore";
import { applyTheme } from "./theme/themeEngine";
import { Sidebar, items } from "./components/Sidebar";
import { TopBar } from "./components/TopBar";
import { Styles } from "./components/Styles";
import { PagesSection } from "./components/PagesSection";
import { ShortcutsSection, type Shortcut } from "./components/ShortcutsSection";
import { BackgroundSection } from "./components/BackgroundSection";
import {
  HardwareSection,
  type ChartType,
  type Process,
  type Sample,
} from "./components/HardwareSection";
import { ErrorBanner } from "./components/ErrorBanner";
import { AgentConsoleSection } from "./components/AgentConsoleSection";
import { DiscordSection } from "./components/DiscordSection";
import { SteamSection } from "./components/SteamSection";
import { ObsSection } from "./components/ObsSection";
import { AccessibilitySection } from "./components/AccessibilitySection";
import { ConnectionSection } from "./components/ConnectionSection";
import { GeneralSection } from "./components/GeneralSection";
import { AdvancedSection } from "./components/AdvancedSection";
import { NowPlayingSection } from "./components/NowPlayingSection";
import { VoiceAssistantPage } from "./components/VoiceAssistantPage";
import { ReactiveMargins } from "./components/ReactiveMargins";
import {
  diagnoseConnectionError,
  websocketDisconnected,
  type ConnectionError,
} from "./utils/connectionErrors";

const pages: Record<string, string> = {
  dashboard: "Panel principal",
  launcher: "Lanzador",
  media: "Multimedia",
  energy: "Energía",
  settings: "Ajustes",
};
export default function App() {
  const [section, select] = useState("Estilos y Colores");
  const [s, set] = useState<Settings>();
  const [visible, setVisible] = useState(!document.hidden);
  useEffect(() => {
    const update = () => setVisible(!document.hidden);
    document.addEventListener("visibilitychange", update);
    return () => document.removeEventListener("visibilitychange", update);
  }, []);
  const hardware = section === "Hardware en vivo";
  const audio = section === "Música en vivo" || !!s?.media.reactiveMargins;
  useEffect(() => {
    const view = !visible ? "idle" : hardware ? (audio ? "full" : "stats")
      : audio ? "media" : "presence";
    request("view", view).catch(fail);
  }, [visible, hardware, audio]);
  const [stats, live] = useState<Stats | null>(null);
  const [status, show] = useState("");
  const [diag, setDiag] = useState<ConnectionError | null>(null);
  const [qr, display] = useState("");
  const [media, background] = useState("");
  const [net, network] = useState<Record<string, string>>({});
  const [ping, latency] = useState<number>();
  const [apps, list] = useState<Shortcut[]>([]);
  const [bundled, available] = useState(false);
  const [starting, waiting] = useState(true);
  const [startup, login] = useState<boolean | null>(null);
  const [preferences, setPreferences] = useState<Preferences | null>(null);
  const [security, setSecurity] = useState<SecurityInfo | null>(null);
  const [version, setVersion] = useState("1.0.0");
  const [chart, setChart] = useState<ChartType>("donut");
  const [history, sample] = useState<Sample[]>([]);
  const [procs, procsList] = useState<Process[]>([]);
  const [procsError, procsFail] = useState<string | null>(null);
  const [nowPlaying, setNowPlaying] = useState<MediaInfo | null>(null);
  const bandsRef = useRef<number[]>([]);
  function fail(e: unknown) {
    setDiag(diagnoseConnectionError(e));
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
      setDiag(null);
    } catch (e) {
      fail(e);
    }
  }
  async function reloadApps() {
    try {
      list(await request("apps"));
    } catch (e) {
      fail(e);
    }
  }
  async function addApp(name: string, path: string) {
    try {
      await request("add", { name, path });
      await reloadApps();
    } catch (e) {
      fail(e);
    }
  }
  async function deleteApp(id: string) {
    try {
      await request("removeApp", id);
      await reloadApps();
    } catch (e) {
      fail(e);
    }
  }
  async function runApp(id: string) {
    try {
      await request("openApp", id);
    } catch (e) {
      fail(e);
    }
  }
  async function browse() {
    try {
      return (await request("browse")) || "";
    } catch (e) {
      fail(e);
      return "";
    }
  }
  useEffect(() => {
    refresh().finally(() => waiting(false));
    request("bundled").then(available).catch(fail);
    request("startup").then(login).catch(fail);
    request("prefs").then(setPreferences).catch(fail);
    request("security").then(setSecurity).catch(() => {});
    request("appVersion").then(setVersion).catch(() => {});
    return watch(
      (event) => {
        if (event && event.type === "audio" && event.audio_bands) {
          bandsRef.current = event.audio_bands;
          return;
        }
        live(previous => {
          if (previous && event && event.cpu === undefined && previous.cpu === undefined &&
              previous.phones === event.phones) return previous;
          return event;
        });
        if (!event) {
          set(undefined);
          display("");
          bandsRef.current = [];
          setNowPlaying(null);
          setDiag((current) =>
            current && current.kind !== "ws" ? current : websocketDisconnected(),
          );
        } else {
          if (event.media) setNowPlaying(previous =>
            previous?.available === false && event.media?.available === false ? previous : event.media!);
          if (event.media && event.media.status !== "playing")
            bandsRef.current = [];
          setDiag((current) => (current?.kind === "ws" ? null : current));
        }
      },
      store.receive,
      refresh,
    );
  }, []);
  useEffect(() => {
    if (section === "Conexión del teléfono" || section === "Consola / Agente")
      request("network").then(network).catch(fail);
    if (["Atajos", "Discord", "Steam", "OBS Studio"].includes(section))
      request("apps").then(list).catch(fail);
  }, [section, !!stats]);
  useEffect(() => {
    if (!visible || !stats) {
      latency(undefined);
      return;
    }
    const probe = async () => {
      const start = performance.now();
      try {
        await request("ping");
        latency(Math.round(performance.now() - start));
      } catch {
        latency(undefined);
      }
    };
    probe();
    const id = setInterval(probe, 10000);
    return () => clearInterval(id);
  }, [!!stats, visible]);
  useEffect(() => {
    if (!visible || !hardware || stats?.cpu === undefined) return;
    sample((prev) =>
      [
        ...prev,
        {
          cpu: stats.cpu ?? 0,
          ram: stats.ram?.porcentaje ?? 0,
          disk: stats.disco?.porcentaje ?? 0,
        },
      ].slice(-30),
    );
  }, [stats, hardware, visible]);
  useEffect(() => {
    if (!visible || !hardware || !stats) return;
    let disposed = false;
    let running = false;
    const poll = async () => {
      if (running) return;
      running = true;
      try {
        const result = (await request("processes")) as Process[];
        if (disposed) return;
        procsList(Array.isArray(result) ? result : []);
        procsFail(null);
      } catch {
        if (!disposed) procsFail("No se pudo leer el consumo por aplicación.");
      } finally {
        running = false;
      }
    };
    poll();
    const id = setInterval(poll, 10000);
    return () => {
      disposed = true;
      clearInterval(id);
    };
  }, [hardware, visible, !!stats]);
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
  function savePreference(patch: Partial<Preferences>) {
    setPreferences((current) => (current ? { ...current, ...patch } : current));
    request("setPref", patch).then(setPreferences).catch(fail);
  }
  function reloadSecurity() {
    request("security").then(setSecurity).catch(() => {});
  }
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
    "Fondo Multimedia": b ? !!b.filename : undefined,
  };
  const edit = store.edit;
  function panel(s: Settings) {
    const { background: b } = s;
    function savePages(next: string[]) {
      edit((x) => ({ ...x, pages: next }));
    }
    function saveIntegration(
      key: keyof Settings["integrations"],
      value: string | number,
    ) {
      edit((x) => ({
        ...x,
        integrations: { ...x.integrations, [key]: value },
      }));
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
          <PagesSection
            pages={s.pages}
            allIds={Object.keys(pages)}
            savePages={savePages}
          />
        );
      case "Atajos":
        return (
          <ShortcutsSection
            apps={apps}
            reload={reloadApps}
            onDelete={deleteApp}
            onRun={runApp}
            onBrowse={browse}
          />
        );
      case "Fondo Multimedia":
        return (
          <BackgroundSection
            background={b}
            previewURL={media}
            oledMode={s.theme.oledMode}
            saving={status === "Guardando…"}
            onUpload={async (file) => {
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
            onRemove={() =>
              request("remove").then(store.receive).catch(fail)
            }
            onChange={(key, value) =>
              edit((x) => ({
                ...x,
                background: { ...x.background, [key]: value },
              }))
            }
          />
        );
      case "Hardware en vivo":
        return (
          <HardwareSection
            stats={stats}
            history={history}
            chartType={chart}
            setChartType={setChart}
            widgets={s.widgets}
            onToggleWidget={(key, value) =>
              edit((x) => ({ ...x, widgets: { ...x.widgets, [key]: value } }))
            }
            processes={procs}
            processesError={procsError}
          />
        );
      case "Pantalla / Accesibilidad":
        return (
          <AccessibilitySection
            value={s.accessibility}
            onChange={(patch) =>
              edit((x) => ({
                ...x,
                accessibility: { ...x.accessibility, ...patch },
              }))
            }
          />
        );
      case "Conexión del teléfono":
        return (
          <ConnectionSection
            stats={stats}
            net={net}
            onRefreshNetwork={() =>
              request("network").then(network).catch(fail)
            }
            onShowQR={showQR}
          />
        );
      case "Consola / Agente":
        return (
          <AgentConsoleSection
            stats={stats}
            net={net}
            ping={ping}
            status={status}
            onRefreshNetwork={() =>
              request("network").then(network).catch(fail)
            }
          />
        );
      case "Discord":
        return (
          <DiscordSection
            apps={apps}
            onAdd={addApp}
            onDelete={deleteApp}
            onRun={runApp}
            onBrowse={browse}
            integrations={s.integrations}
            onSave={saveIntegration}
          />
        );
      case "Steam":
        return (
          <SteamSection
            apps={apps}
            onAdd={addApp}
            onDelete={deleteApp}
            onRun={runApp}
            onBrowse={browse}
            integrations={s.integrations}
            onSave={saveIntegration}
          />
        );
      case "OBS Studio":
        return (
          <ObsSection
            apps={apps}
            onAdd={addApp}
            onDelete={deleteApp}
            onRun={runApp}
            onBrowse={browse}
            integrations={s.integrations}
            onSave={saveIntegration}
          />
        );
      case "Música en vivo":
        return (
          <NowPlayingSection
            media={nowPlaying}
            bands={bandsRef}
            settings={s.media}
            onChange={(patch) =>
              edit((x) => ({ ...x, media: { ...x.media, ...patch } }))
            }
            onAction={(action) =>
              request("mediaAction", action).catch(fail)
            }
          />
        );
      case "General":
        return (
          <GeneralSection
            startup={startup}
            onStartup={(value) =>
              request("startup", value).then(login).catch(fail)
            }
            preferences={preferences}
            onPreference={savePreference}
            version={version}
          />
        );
      case "Avanzado":
        return (
          <AdvancedSection
            security={security}
            onError={fail}
            onSync={refresh}
            onReloadSecurity={reloadSecurity}
          />
        );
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
      <ReactiveMargins
        bands={bandsRef}
        style={s?.media.marginStyle ?? "waves"}
        enabled={visible && !!s?.media.reactiveMargins && nowPlaying?.status === "playing"}
      />
      <TopBar
        version={version}
        connected={!!stats}
        phones={stats?.phones}
        qr={showQR}
        ping={ping}
        showPing={s?.widgets.showPing}
        onTogglePing={(value) =>
          edit((x) => ({ ...x, widgets: { ...x.widgets, showPing: value } }))
        }
      />
      <div className="layout">
        <Sidebar active={section} select={select} flags={flags} />
        <main key={section}>
          {visible && media && (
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
          <section className={section === "Voz / Asistente" ? "is-voice" : undefined}>
            {diag && (
              <ErrorBanner
                error={diag}
                onRetry={() => request("retry").then(refresh).catch(fail)}
                onDismiss={() => setDiag(null)}
              />
            )}
            {section !== "Voz / Asistente" && (
              <div className="heading">
                <h3>{items.find((i) => i[1] === section)?.[0]}</h3>
                <h1>{section}</h1>
                <small>{status}</small>
              </div>
            )}
            {section === "Voz / Asistente" ? (
              <VoiceAssistantPage />
            ) : s ? (
              panel(s)
            ) : (
              <article>
                <h2>{starting ? "Conectando con el agente…" : "Conecta el agente local"}</h2>
                <p>
                  {starting
                    ? "El agente puede tardar unos segundos en iniciar."
                    : "Inicia PocketPCAgent.exe o selecciona el config.json del agente abierto."}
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
                      setDiag(null);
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
