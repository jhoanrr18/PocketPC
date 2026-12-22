import { AreaChart, BarChart3, Gauge, LineChart, PieChart } from "lucide-react";
import type { Stats } from "../api/client";

export type ChartType = "donut" | "bars" | "lines" | "area" | "gauge";
export type Process = { pid: number; name: string; cpu: number; ram_mb: number };
export type Sample = { cpu: number; ram: number; disk: number };

const chartTypes: [ChartType, string, typeof PieChart][] = [
  ["donut", "Dona", PieChart],
  ["bars", "Barras", BarChart3],
  ["lines", "Líneas", LineChart],
  ["area", "Área", AreaChart],
  ["gauge", "Medidor", Gauge],
];

const clamp = (v: number) => Math.max(0, Math.min(100, v || 0));
const COLORS = { cpu: "var(--button)", ram: "var(--accent)", disk: "#a78bfa" };

function formatRam(mb: number) {
  return mb >= 1024 ? (mb / 1024).toFixed(2) + " GB" : Math.round(mb) + " MB";
}

function Donut({
  value,
  label,
  color,
}: {
  value: number;
  label: string;
  color: string;
}) {
  const r = 42;
  const c = 2 * Math.PI * r;
  const pct = clamp(value);
  return (
    <div className="chart-donut">
      <svg viewBox="0 0 100 100" width="118" height="118">
        <circle className="donut-track" cx="50" cy="50" r={r} />
        <circle
          cx="50"
          cy="50"
          r={r}
          style={{
            stroke: color,
            strokeDasharray: c,
            strokeDashoffset: c * (1 - pct / 100),
          }}
          transform="rotate(-90 50 50)"
        />
        <text className="donut-text" x="50" y="56">
          {Math.round(pct)}%
        </text>
      </svg>
      <small>{label}</small>
    </div>
  );
}

function Bars({
  values,
}: {
  values: { label: string; value: number; color: string }[];
}) {
  return (
    <div className="chart-bars">
      {values.map((v) => (
        <div className="bar-col" key={v.label}>
          <b>{Math.round(clamp(v.value))}%</b>
          <div className="bar-track">
            <div
              className="bar-fill"
              style={{ height: clamp(v.value) + "%", background: v.color }}
            />
          </div>
          <small>{v.label}</small>
        </div>
      ))}
    </div>
  );
}

const W = 320;
const H = 130;
const PAD = 8;

function toPoints(data: number[]) {
  const values = data.length >= 2 ? data : [data[0] ?? 0, data[0] ?? 0];
  const last = values.length - 1;
  return values.map((value, i) => {
    const x = PAD + (i / last) * (W - PAD * 2);
    const y = H - PAD - (clamp(value) / 100) * (H - PAD * 2);
    return [x, y] as const;
  });
}

function toPath(points: readonly (readonly [number, number])[]) {
  return points
    .map(([x, y], i) => `${i ? "L" : "M"}${x.toFixed(1)} ${y.toFixed(1)}`)
    .join(" ");
}

function Trends({
  cpu,
  ram,
  filled,
}: {
  cpu: number[];
  ram: number[];
  filled: boolean;
}) {
  const cpuPoints = toPoints(cpu);
  const ramPoints = toPoints(ram);
  const cpuPath = toPath(cpuPoints);
  const areaPath =
    cpuPath +
    ` L${cpuPoints[cpuPoints.length - 1][0].toFixed(1)} ${H - PAD}` +
    ` L${cpuPoints[0][0].toFixed(1)} ${H - PAD} Z`;
  return (
    <div className="chart-svg">
      <svg viewBox={`0 0 ${W} ${H}`}>
        <defs>
          <linearGradient id="areaFill" x1="0" y1="0" x2="0" y2="1">
            <stop offset="0%" stopColor="var(--button)" stopOpacity="0.55" />
            <stop offset="100%" stopColor="var(--button)" stopOpacity="0.02" />
          </linearGradient>
        </defs>
        {[25, 50, 75].map((g) => (
          <line
            key={g}
            className="grid-line"
            x1={PAD}
            x2={W - PAD}
            y1={H - PAD - (g / 100) * (H - PAD * 2)}
            y2={H - PAD - (g / 100) * (H - PAD * 2)}
          />
        ))}
        {filled ? (
          <path d={areaPath} fill="url(#areaFill)" />
        ) : (
          <path d={toPath(ramPoints)} className="series-ram" />
        )}
        <path d={cpuPath} className="series-cpu" />
      </svg>
      <div className="chart-legend">
        <span>
          <i style={{ background: COLORS.cpu }} /> CPU
        </span>
        {!filled && (
          <span>
            <i style={{ background: COLORS.ram }} /> RAM
          </span>
        )}
        <small>últimos {Math.max(cpu.length, 2)} s</small>
      </div>
    </div>
  );
}

function pointOn(cx: number, cy: number, r: number, t: number) {
  const rad = (t * Math.PI) / 180;
  return [cx - r * Math.cos(rad), cy - r * Math.sin(rad)] as const;
}

function arcPath(cx: number, cy: number, r: number, t0: number, t1: number) {
  const [x0, y0] = pointOn(cx, cy, r, t0);
  const [x1, y1] = pointOn(cx, cy, r, t1);
  const large = t1 - t0 > 180 ? 1 : 0;
  return `M ${x0.toFixed(1)} ${y0.toFixed(1)} A ${r} ${r} 0 ${large} 1 ${x1.toFixed(1)} ${y1.toFixed(1)}`;
}

function RadialGauge({ value }: { value: number }) {
  const v = clamp(value);
  const cx = 100;
  const cy = 96;
  const r = 74;
  const t = (v / 100) * 180;
  const [nx, ny] = pointOn(cx, cy, r - 12, t);
  const color = v < 50 ? "var(--button)" : v <= 80 ? "#ffcf5b" : "#ff5b7f";
  return (
    <div className="chart-gauge">
      <svg viewBox="0 0 200 120" width="230" height="138">
        <path className="gauge-track" d={arcPath(cx, cy, r, 0, 180)} />
        <path d={arcPath(cx, cy, r, 0, t)} style={{ stroke: color }} />
        <line
          className="gauge-needle"
          x1={cx}
          y1={cy}
          x2={nx}
          y2={ny}
          style={{ stroke: color }}
        />
        <circle cx={cx} cy={cy} r="7" style={{ fill: color }} />
        <text className="gauge-text" x={cx} y={cy - 18}>
          {Math.round(v)}%
        </text>
      </svg>
      <small>Uso de CPU</small>
    </div>
  );
}

export function HardwareSection({
  stats,
  history,
  chartType,
  setChartType,
  widgets,
  onToggleWidget,
  processes,
  processesError,
}: {
  stats: Stats | null;
  history: Sample[];
  chartType: ChartType;
  setChartType: (type: ChartType) => void;
  widgets: {
    showCpu: boolean;
    showRam: boolean;
    showThreads: boolean;
    showDisk: boolean;
  };
  onToggleWidget: (key: keyof typeof widgets, value: boolean) => void;
  processes: Process[];
  processesError: string | null;
}) {
  const cpu = stats?.cpu ?? 0;
  const ram = stats?.ram?.porcentaje ?? 0;
  const disk = stats?.disco?.porcentaje ?? 0;
  const threads = stats?.hilos_activos ?? 0;
  const cpuSeries = history.map((h) => h.cpu);
  const ramSeries = history.map((h) => h.ram);
  const maxCpu = Math.max(1, ...processes.map((p) => p.cpu));

  const metrics = [
    { label: "CPU", value: cpu, color: COLORS.cpu },
    { label: "RAM", value: ram, color: COLORS.ram },
    { label: "Disco", value: disk, color: COLORS.disk },
  ];

  const toggles: [keyof typeof widgets, string, string][] = [
    ["showCpu", "CPU", "CPU · " + (stats?.cpu ?? "—") + " %"],
    ["showRam", "RAM", "RAM · " + (stats?.ram?.porcentaje ?? "—") + " %"],
    ["showThreads", "Hilos", "Hilos · " + (stats?.hilos_activos ?? "—")],
    ["showDisk", "Disco", "Disco · " + (stats?.disco?.porcentaje ?? "—") + " %"],
  ];

  return (
    <>
      <article>
        <h2>Gráfica en vivo</h2>
        <p className="hint">
          Elige cómo visualizar las métricas de tu PC. Los datos llegan cada
          segundo desde el agente local.
        </p>
        <div className="chart-switch">
          {chartTypes.map(([id, label, Icon]) => (
            <button
              key={id}
              className={"chart-tab" + (id === chartType ? " is-active" : "")}
              aria-current={id === chartType}
              onClick={() => setChartType(id)}
            >
              <Icon size={16} /> {label}
            </button>
          ))}
        </div>
        <div className="chart-stage">
          {chartType === "donut" && (
            <div className="chart-donuts">
              {metrics.map((m) => (
                <Donut
                  key={m.label}
                  value={m.value}
                  label={m.label}
                  color={m.color}
                />
              ))}
            </div>
          )}
          {chartType === "bars" && <Bars values={metrics} />}
          {chartType === "lines" && (
            <Trends cpu={cpuSeries} ram={ramSeries} filled={false} />
          )}
          {chartType === "area" && (
            <Trends cpu={cpuSeries} ram={ramSeries} filled />
          )}
          {chartType === "gauge" && <RadialGauge value={cpu} />}
        </div>
      </article>
      <article>
        <h2>Qué se envía al teléfono</h2>
        {toggles.map(([key, label, text]) => (
          <label className="row" key={key}>
            {text}
            <input
              type="checkbox"
              role="switch"
              checked={widgets[key]}
              onChange={() => onToggleWidget(key, !widgets[key])}
            />
          </label>
        ))}
        <small className="threads-note">Hilos activos en el PC: {threads}</small>
      </article>
      <article>
        <h2>Consumo por aplicación</h2>
        <p className="hint">
          Procesos que más CPU y RAM consumen en este momento.
        </p>
        {processesError ? (
          <p className="warn-line">{processesError}</p>
        ) : processes.length ? (
          <div className="proc-list">
            <div className="proc-row proc-head">
              <span>Proceso</span>
              <span>CPU</span>
              <span>RAM</span>
              <span />
            </div>
            {processes.map((p) => (
              <div className="proc-row" key={p.pid}>
                <span className="proc-name" title={p.name}>
                  {p.name}
                </span>
                <span className="proc-cpu">{p.cpu}%</span>
                <span className="proc-ram">{formatRam(p.ram_mb)}</span>
                <span className="proc-bar">
                  <i style={{ width: (p.cpu / maxCpu) * 100 + "%" }} />
                </span>
              </div>
            ))}
          </div>
        ) : (
          <p className="empty">Sin datos de procesos todavía.</p>
        )}
      </article>
    </>
  );
}
