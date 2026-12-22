import type { Settings } from "../api/client";
export const palettes = [
  ["neon", "Cyber Mint", "#00F5D4", "#70DAFF", "#081322"],
  ["neon", "Synthwave", "#FF2A6D", "#05F5FF", "#180924"],
  ["neon", "Plasma", "#B6FF00", "#FF58DD", "#100B21"],
  ["pastel", "Aurora", "#FFB5A7", "#754056", "#FFECE6"],
  ["pastel", "Lavanda", "#CDB4DB", "#51447B", "#EDE8FF"],
  ["minimal", "Pizarra", "#3B82F6", "#CBD5E1", "#172033"],
  ["minimal", "Esmeralda", "#10B981", "#A7F3D0", "#102820"],
];
function ink(hex: string) {
  const [r, g, b] = [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16));
  return r * 0.299 + g * 0.587 + b * 0.114 > 145 ? "#10131b" : "#f5f8ff";
}
export function applyTheme(s: Settings) {
  const [button, accent, fill = accent] = s.theme.colors;
  const bg = s.theme.oledMode
    ? "black"
    : s.background.filename && s.background.type !== "none"
      ? "transparent"
      : fill;
  const vars = { button, accent, fill, bg, ink: ink(fill), label: ink(button) };
  for (const [key, value] of Object.entries(vars))
    document.documentElement.style.setProperty("--" + key, value);
}
