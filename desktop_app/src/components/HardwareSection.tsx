import { AreaChart, BarChart3, Gauge, LineChart, PieChart } from "lucide-react";
import type { Stats } from "../api/client";

export type ChartType = "donut" | "bar" | "line" | "area" | "gauge";
export type Process = {
  pid: number;
  name: string;
  cpu: number;
  ram_mb: number;
};
export type Sample = { cpu: number; ram: number; disk: number };

const chartTypes: [ChartType, string, typeof PieChart][] = [
  ["donut", "Dona", PieChart],
  ["bar", "Barras", BarChart3],
  ["line", "Líneas", LineChart],
  ["area", "Área", AreaChart],
  ["gauge", "Medidor", Gauge],
];

const clamp = (v: number) => Math.max(0, Math.min(100, v || 0));
const COLORS = { cpu: "#3b82f6", ram: "#00f5d4", disk: "#a855f7" };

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
  series,
  filled,
}: {
  series: { label: string; color: string; data: number[] }[];
  filled: boolean;
}) {
  return (
    <div className="chart-svg">
      <svg viewBox={`0 0 ${W} ${H}`}>
        {[25, 50, 75].map((v) => (
          <line
            key={v}
            className="grid-line"
            x1={PAD}
            x2={W - PAD}
            y1={H - PAD - (v / 100) * (H - PAD * 2)}
            y2={H - PAD - (v / 100) * (H - PAD * 2)}
          />
        ))}
        {series.map((m) => {
          const path = toPath(toPoints(m.data));
          return (
            <g key={m.label} aria-label={m.label}>
              {filled && (
                <path
                  d={path + ` L${W - PAD} ${H - PAD} L${PAD} ${H - PAD} Z`}
                  fill={m.color}
                  fillOpacity=".18"
                />
              )}
              <path
                d={path}
                fill="none"
                stroke={m.color}
                strokeWidth="2.5"
                strokeLinejoin="round"
              />
            </g>
          );
        })}
      </svg>
    </div>
  );
}

function RadialGauge({
  value,
  label,
  color,
}: {
  value: number;
  label: string;
  color: string;
}) {
  const v = clamp(value);
  return (
    <div className="chart-gauge">
      <svg viewBox="0 0 120 106">
        <path className="gauge-track" d="M 26 94 A 48 48 0 1 1 94 94" />
        <path
          d="M 26 94 A 48 48 0 1 1 94 94"
          pathLength="100"
          strokeDasharray={v + " 100"}
          style={{ stroke: color, opacity: v ? 1 : 0 }}
        />
        <text className="gauge-text" x="60" y="67">
          {Math.round(v)}%
        </text>
      </svg>
      <small>{label}</small>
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
  const samples = history.length ? history : [{ cpu, ram, disk }];
  const maxCpu = Math.max(1, ...processes.map((p) => p.cpu));

  const metrics = [
    {
      label: "CPU",
      value: cpu,
      color: COLORS.cpu,
      enabled: widgets.showCpu,
      data: samples.map((h) => h.cpu),
    },
    {
      label: "RAM",
      value: ram,
      color: COLORS.ram,
      enabled: widgets.showRam,
      data: samples.map((h) => h.ram),
    },
    {
      label: "Disco",
      value: disk,
      color: COLORS.disk,
      enabled: widgets.showDisk,
      data: samples.map((h) => h.disk),
    },
  ].filter((m) => m.enabled);

  const toggles: [keyof typeof widgets, string, string][] = [
    ["showCpu", "CPU", "CPU · " + (stats?.cpu ?? "—") + " %"],
    ["showRam", "RAM", "RAM · " + (stats?.ram?.porcentaje ?? "—") + " %"],
    ["showThreads", "Hilos", "Hilos · " + (stats?.hilos_activos ?? "—")],
    [
      "showDisk",
      "Disco",
      "Disco · " + (stats?.disco?.porcentaje ?? "—") + " %",
    ],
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
          {!metrics.length ? (
            <p className="hint">Activa CPU, RAM o Disco para ver la gráfica.</p>
          ) : (
            <>
              {chartType === "donut" && (
                <div className="chart-donuts">
                  {metrics.map((m) => (
                    <Donut key={m.label} {...m} />
                  ))}
                </div>
              )}
              {chartType === "bar" && <Bars values={metrics} />}
              {(chartType === "line" || chartType === "area") && (
                <Trends series={metrics} filled={chartType === "area"} />
              )}
              {chartType === "gauge" && (
                <div className="gauge-grid">
                  {metrics.map((m) => (
                    <RadialGauge key={m.label} {...m} />
                  ))}
                </div>
              )}
              {["bar", "line", "area"].includes(chartType) && (
                <div className="chart-legend">
                  {metrics.map((m) => (
                    <span key={m.label}>
                      <i style={{ background: m.color }} />
                      {m.label} {Math.round(clamp(m.value))}%
                    </span>
                  ))}
                </div>
              )}
            </>
          )}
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
        <small className="threads-note">
          Hilos activos en el PC: {threads}
        </small>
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
