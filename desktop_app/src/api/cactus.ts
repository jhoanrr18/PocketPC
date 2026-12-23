import { request } from "../api/client";

// Normalize recordings and WAV files for Whistle without a native audio dependency.
async function pcm16(blob: Blob) {
  const ctx = new OfflineAudioContext(1, 1, 16000);
  const audio = await ctx.decodeAudioData(await blob.arrayBuffer());
  if (audio.duration > 180 || !audio.length)
    throw Error("Usa un clip de hasta 3 minutos.");
  const data = new ArrayBuffer(44 + audio.length * 2);
  const view = new DataView(data);
  const tag = (at: number, name: string) =>
    [...name].forEach((c, i) => view.setUint8(at + i, c.charCodeAt(0)));
  tag(0, "RIFF");
  view.setUint32(4, data.byteLength - 8, true);
  tag(8, "WAVEfmt ");
  view.setUint32(16, 16, true);
  view.setUint16(20, 1, true);
  view.setUint16(22, 1, true);
  view.setUint32(24, 16000, true);
  view.setUint32(28, 32000, true);
  view.setUint16(32, 2, true);
  view.setUint16(34, 16, true);
  tag(36, "data");
  view.setUint32(40, data.byteLength - 44, true);
  const channels = Array.from({ length: audio.numberOfChannels }, (_, i) =>
    audio.getChannelData(i),
  );
  for (let i = 0; i < audio.length; i++) {
    let sample = 0;
    for (const ch of channels) sample += ch[i];
    sample = Math.max(-1, Math.min(1, sample / channels.length));
    view.setInt16(44 + i * 2, Math.round(sample * 32767), true);
  }
  return data;
}

export async function runCactus(input: string | Blob, command = false) {
  if (typeof input === "string") {
    const { results } = await request("aiWeather", { prompt: input });
    return results?.length
      ? results
          .map(
            (r: { city: string; temp_c: number }) =>
              `Clima de demostración en ${r.city} · ${r.temp_c} °C · Despejado`,
          )
          .join("\n")
      : "No se detectó una consulta de clima.";
  }
  if (!input.size || input.size > 12 * 1024 * 1024)
    throw Error("Selecciona un archivo de hasta 12 MB.");
  if (input.type.startsWith("image/")) {
    const { description } = await request("aiImage", {
      name: "photo.png",
      bytes: await input.arrayBuffer(),
    });
    if (typeof description === "string") return description;
    const { scene, objects } = description ?? {};
    if (Array.isArray(objects)) {
      const names = objects.map((o) => o.name).filter(Boolean);
      return [
        scene?.style && `Estilo · ${scene.style}`,
        scene?.background && `Fondo · ${scene.background}`,
        names.length
          ? `Objetos · ${names.join(", ")}`
          : "Sin objetos reconocidos.",
      ]
        .filter(Boolean)
        .join("\n");
    }
    return JSON.stringify(description, null, 2);
  }
  const { text } = await request(command ? "aiSpeech" : "aiAudio", {
    name: "clip.wav",
    bytes: await pcm16(input),
  });
  if (!text?.trim()) throw Error("No se detectó voz en el audio.");
  return text;
}
