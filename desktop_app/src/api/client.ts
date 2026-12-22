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
  };
  pages: string[];
};
export type Stats = {
  online?: boolean;
  phones?: number;
  settings?: Settings;
  cpu?: number;
  ram?: { porcentaje: number };
  disco?: { porcentaje: number };
  hilos_activos?: number;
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
