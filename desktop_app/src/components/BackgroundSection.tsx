import { useRef, useState } from "react";
import { ImagePlus, Trash2, UploadCloud } from "lucide-react";

type Background = {
  type: string;
  filename: string | null;
  blur: number;
  opacity: number;
};

const ACCEPT = ".png,.jpg,.jpeg,.webp,.gif,.mp4,.webm";

export function BackgroundSection({
  background: b,
  previewURL,
  oledMode,
  saving,
  onUpload,
  onRemove,
  onChange,
}: {
  background: Background;
  previewURL: string;
  oledMode: boolean;
  saving: boolean;
  onUpload: (file: File) => void;
  onRemove: () => void;
  onChange: (key: "blur" | "opacity", value: number) => void;
}) {
  const [drag, setDrag] = useState(false);
  const input = useRef<HTMLInputElement>(null);

  function pick(file: File | undefined) {
    if (file) onUpload(file);
  }

  return (
    <>
      <article>
        <h2>Imagen, GIF o video</h2>
        <p className="hint">
          Arrastra un archivo aquí o haz clic para elegirlo. Se aplicará como
          fondo del teléfono.
        </p>
        {oledMode && (
          <p className="warn-line">
            El Modo OLED está activo y oculta el fondo. Desactívalo para verlo.
          </p>
        )}
        <div
          className={"dropzone" + (drag ? " is-drag" : "")}
          role="button"
          tabIndex={0}
          onClick={() => input.current?.click()}
          onKeyDown={(e) => {
            if (e.key === "Enter" || e.key === " ") input.current?.click();
          }}
          onDragOver={(e) => {
            e.preventDefault();
            setDrag(true);
          }}
          onDragLeave={() => setDrag(false)}
          onDrop={(e) => {
            e.preventDefault();
            setDrag(false);
            pick(e.dataTransfer.files?.[0]);
          }}
        >
          <UploadCloud size={30} />
          <strong>Suelta tu archivo aquí</strong>
          <small>PNG, JPG, WEBP, GIF, MP4 o WEBM</small>
          <input
            ref={input}
            type="file"
            accept={ACCEPT}
            hidden
            disabled={saving}
            onChange={(e) => {
              pick(e.target.files?.[0]);
              e.target.value = "";
            }}
          />
        </div>
        <button
          disabled={!b.filename || saving}
          onClick={onRemove}
        >
          <Trash2 size={16} /> Quitar fondo
        </button>
      </article>
      <article>
        <h2>Vista previa en vivo</h2>
        <div className="bg-preview">
          {previewURL ? (
            <div
              className="bg-preview-shot"
              style={{
                opacity: b.opacity,
                filter: `blur(${b.blur}px)`,
              }}
            >
              {b.type === "video" ? (
                <video src={previewURL} autoPlay muted loop />
              ) : (
                <img src={previewURL} />
              )}
            </div>
          ) : (
            <div className="bg-preview-empty">
              <ImagePlus size={26} />
              <span>
                {oledMode ? "Modo OLED activo" : "Sin fondo seleccionado"}
              </span>
            </div>
          )}
          <div className="bg-preview-ui">
            <span className="bg-preview-bar" />
            <span className="bg-preview-card" />
            <span className="bg-preview-btn" />
          </div>
        </div>
        <div className="slider-row">
          <span>Desenfoque</span>
          <input
            type="range"
            min="0"
            max="30"
            step="1"
            value={b.blur}
            onChange={(e) => onChange("blur", +e.target.value)}
          />
          <b>{b.blur} px</b>
        </div>
        <div className="slider-row">
          <span>Opacidad</span>
          <input
            type="range"
            min="0"
            max="1"
            step="0.01"
            value={b.opacity}
            onChange={(e) => onChange("opacity", +e.target.value)}
          />
          <b>{Math.round(b.opacity * 100)} %</b>
        </div>
      </article>
    </>
  );
}
