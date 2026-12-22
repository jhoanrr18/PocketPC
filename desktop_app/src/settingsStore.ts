import { request, type Settings } from "./api/client";
type Edit = (s: Settings) => Settings;
export function createStore(
  render: (s: Settings) => void,
  status: (msg: string) => void,
  fail: (e: unknown) => void,
) {
  let saved: Settings | undefined,
    pending: Edit[] = [],
    busy = false,
    timer: number;
  function paint() {
    if (saved) render(pending.reduce((s, f) => f(s), saved));
  }
  function receive(s: Settings) {
    saved = s;
    paint();
  }
  async function flush() {
    if (!saved || busy || !pending.length) return;
    busy = true;
    const batch = pending.length;
    try {
      saved = await request(
        "save",
        pending.reduce((s, f) => f(s), saved),
      );
      status("Guardado");
    } catch (e) {
      status("Sin guardar");
      fail(e);
    } finally {
      pending.splice(0, batch);
      busy = false;
      paint();
      if (pending.length) queue();
    }
  }
  function queue() {
    clearTimeout(timer);
    timer = window.setTimeout(flush, 250);
  }
  function edit(f: Edit) {
    pending.push(f);
    status("Guardando…");
    paint();
    queue();
  }
  return { receive, edit };
}
