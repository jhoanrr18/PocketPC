export type Settings = {
  theme: { preset: string; colors: string[]; oledMode: boolean };
  background: {
    type: string;
    filename: string | null;
    blur: number;
    opacity: number;
  };
  widgets: {
    showCpu: boolean;
    showRam: boolean;
    showThreads: boolean;
    showDisk: boolean;
    showPing: boolean;
  };
  accessibility: {
    textScale: number;
    highContrast: boolean;
    reduceMotion: boolean;
    haptics: boolean;
    keepScreenOn: boolean;
    orientation: "auto" | "portrait" | "landscape";
    touchDensity: "compact" | "normal" | "large";
    confirmPower: boolean;
    clickSound: boolean;
  };
  pages: string[];
  integrations: {
    discordClientId: string;
    obsPort: number;
    obsPassword: string;
    steamId: string;
    steamApiKey: string;
  };
  media: {
    showNowPlaying: boolean;
    reactiveMargins: boolean;
    marginStyle: MarginStyle;
  };
};
export type MarginStyle = "waves" | "bars" | "pulse";
export type MediaInfo = {
  available: boolean;
  title?: string;
  artist?: string;
  album?: string;
  source?: string;
  sourceId?: string;
  status?: "playing" | "paused" | "stopped" | "unknown";
  positionMs?: number;
  durationMs?: number;
  thumbnail?: string | null;
};
export type Stats = {
  type?: string;
  online?: boolean;
  phones?: number;
  settings?: Settings;
  cpu?: number;
  ram?: { porcentaje: number };
  disco?: { porcentaje: number };
  hilos_activos?: number;
  media?: MediaInfo;
  audio_bands?: number[];
};
export type Preferences = {
  language: "es" | "en";
  timeFormat: "12" | "24";
  temperature: "c" | "f";
  startMinimized: boolean;
  closeToTray: boolean;
  notifyConnect: boolean;
  notifyUpdates: boolean;
};
export type SecurityInfo = {
  token: string;
  port: number;
  configPath: string | null;
};
declare global {
  interface Window {
    agent: {
      request: (key: string, value?: unknown) => Promise<any>;
      listen: (cb: (event: Stats | null) => void) => () => void;
    };
  }
}
export const request = window.agent.request;
export async function mediaURL(key: string, name?: string) {
  const { bytes, type } = await request(key, name);
  return URL.createObjectURL(new Blob([bytes], { type }));
}
