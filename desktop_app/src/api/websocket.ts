import type { Stats, Settings } from "./client";
// Electron owns the authenticated socket and reconnects after a disconnect.
export function watch(
  onStats: (s: Stats | null) => void,
  onSettings: (s: Settings) => void,
  onConnect: () => void,
) {
  return window.agent.listen((event) => {
    if (event?.online) {
      onConnect();
      return;
    }
    if (event?.settings) onSettings(event.settings);
    onStats(event);
  });
}
