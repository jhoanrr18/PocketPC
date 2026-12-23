import { useEffect, useRef } from "react";
import type { MarginStyle } from "../api/client";
import type { BandsRef } from "./NowPlayingSection";

function bandAt(bands: number[], index: number) {
  if (!bands.length) return 0;
  return bands[Math.min(bands.length - 1, Math.max(0, index))] ?? 0;
}

function cssVar(name: string, fallback: string) {
  const value = getComputedStyle(document.documentElement)
    .getPropertyValue(name)
    .trim();
  return value || fallback;
}

/** Overlay de <canvas> fijo, transparente a los clics, que reacciona al audio. */
export function ReactiveMargins({
  bands,
  style,
  enabled,
}: {
  bands: BandsRef;
  style: MarginStyle;
  enabled: boolean;
}) {
  const canvasRef = useRef<HTMLCanvasElement>(null);
  const styleRef = useRef(style);
  styleRef.current = style;

  useEffect(() => {
    if (!enabled) return;
    const canvas = canvasRef.current;
    const ctx = canvas?.getContext("2d");
    if (!canvas || !ctx) return;
    let raf = 0;
    let phase = 0;

    let previous = -Infinity;
    const draw = (time: number) => {
      raf = requestAnimationFrame(draw);
      if (time - previous < 1000 / 24) return;
      previous = time;
      const dpr = window.devicePixelRatio || 1;
      const width = window.innerWidth;
      const height = window.innerHeight;
      if (canvas.width !== Math.round(width * dpr) || canvas.height !== Math.round(height * dpr)) {
        canvas.width = Math.round(width * dpr);
        canvas.height = Math.round(height * dpr);
      }
      canvas.style.width = width + "px";
      canvas.style.height = height + "px";
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      ctx.clearRect(0, 0, width, height);

      const values = bands.current;
      const accent = cssVar("--button", "#00f5d4");
      const accent2 = cssVar("--accent", "#70daff");
      const bass = (bandAt(values, 0) + bandAt(values, 1) + bandAt(values, 2)) / 3;
      const energy = values.length
        ? values.reduce((sum, value) => sum + value, 0) / values.length
        : 0;
      const silence = energy < 0.02;
      if (!silence) phase += 0.04 + bass * 0.12;

      const mode = styleRef.current;
      if (mode === "waves") {
        drawWaves(ctx, width, height, values, accent, accent2, phase, bass);
      } else if (mode === "bars") {
        drawBars(ctx, width, height, values, accent, accent2, bass);
      } else {
        drawPulse(ctx, width, height, accent, accent2, bass, energy, phase);
      }
    };
    raf = requestAnimationFrame(draw);
    return () => cancelAnimationFrame(raf);
  }, [enabled, bands]);

  if (!enabled) return null;
  return <canvas ref={canvasRef} className="reactive-margins" aria-hidden />;
}

const WAVE_BANDS = [2, 6, 12, 17];

function drawWaves(
  ctx: CanvasRenderingContext2D,
  width: number,
  height: number,
  bands: number[],
  accent: string,
  accent2: string,
  phase: number,
  bass: number,
) {
  ctx.lineWidth = 2;
  ctx.lineCap = "round";
  const rows = WAVE_BANDS.length;
  for (let row = 0; row < rows; row++) {
    const amplitude = 6 + bandAt(bands, WAVE_BANDS[row]) * 34;
    const depth = 10 + row * 13 + bass * 8;
    ctx.strokeStyle = row % 2 ? accent2 : accent;
    ctx.globalAlpha = 0.16 + bandAt(bands, WAVE_BANDS[row]) * 0.5;
    const freq = 0.014 + row * 0.006;
    const speed = phase * (0.7 + row * 0.25);

    for (const side of [0, 1]) {
      ctx.beginPath();
      const baseY = side ? height - depth : depth;
      for (let x = 0; x <= width; x += 8) {
        const y = baseY + Math.sin(x * freq + speed + row) * amplitude * (side ? -1 : 1);
        if (x === 0) ctx.moveTo(x, y);
        else ctx.lineTo(x, y);
      }
      ctx.stroke();
    }
    for (const side of [0, 1]) {
      ctx.beginPath();
      const baseX = side ? width - depth : depth;
      for (let y = 0; y <= height; y += 8) {
        const x = baseX + Math.sin(y * freq + speed + row) * amplitude * (side ? -1 : 1);
        if (y === 0) ctx.moveTo(x, y);
        else ctx.lineTo(x, y);
      }
      ctx.stroke();
    }
  }
  ctx.globalAlpha = 1;
}

function drawBars(
  ctx: CanvasRenderingContext2D,
  width: number,
  height: number,
  bands: number[],
  accent: string,
  accent2: string,
  bass: number,
) {
  const count = Math.max(1, bands.length);
  const maxLength = 48 + bass * 44;
  ctx.lineWidth = 3;
  ctx.lineCap = "round";
  for (let i = 0; i < count; i++) {
    const value = bandAt(bands, i);
    const length = 4 + value * maxLength;
    const gradient = i / Math.max(1, count - 1);
    ctx.strokeStyle = gradient < 0.5 ? accent : accent2;
    ctx.globalAlpha = 0.2 + value * 0.7;
    const offset = ((i + 0.5) / count) * width;
    const vertical = ((i + 0.5) / count) * height;
    ctx.beginPath();
    ctx.moveTo(offset, 0);
    ctx.lineTo(offset, length);
    ctx.moveTo(offset, height);
    ctx.lineTo(offset, height - length);
    ctx.moveTo(0, vertical);
    ctx.lineTo(length, vertical);
    ctx.moveTo(width, vertical);
    ctx.lineTo(width - length, vertical);
    ctx.stroke();
  }
  ctx.globalAlpha = 1;
}

function drawPulse(
  ctx: CanvasRenderingContext2D,
  width: number,
  height: number,
  accent: string,
  accent2: string,
  bass: number,
  energy: number,
  phase: number,
) {
  const beat = Math.abs(Math.sin(phase * 0.9));
  const strength = Math.min(1, bass * 0.7 + energy * 0.6);
  ctx.lineJoin = "round";
  ctx.shadowColor = accent;
  ctx.shadowBlur = 18 + strength * 60;
  ctx.lineWidth = 3 + strength * 10;
  ctx.strokeStyle = accent;
  ctx.globalAlpha = 0.28 + beat * 0.5;
  roundRect(ctx, 6, 6, width - 12, height - 12, 22);
  ctx.stroke();

  ctx.shadowColor = accent2;
  ctx.shadowBlur = 10 + strength * 40;
  ctx.lineWidth = 1.5 + strength * 4;
  ctx.strokeStyle = accent2;
  ctx.globalAlpha = 0.18 + (1 - beat) * 0.4;
  roundRect(ctx, 14, 14, width - 28, height - 28, 18);
  ctx.stroke();

  ctx.globalAlpha = 1;
  ctx.shadowBlur = 0;
}

function roundRect(
  ctx: CanvasRenderingContext2D,
  x: number,
  y: number,
  width: number,
  height: number,
  radius: number,
) {
  ctx.beginPath();
  ctx.moveTo(x + radius, y);
  ctx.arcTo(x + width, y, x + width, y + height, radius);
  ctx.arcTo(x + width, y + height, x, y + height, radius);
  ctx.arcTo(x, y + height, x, y, radius);
  ctx.arcTo(x, y, x + width, y, radius);
  ctx.closePath();
}
