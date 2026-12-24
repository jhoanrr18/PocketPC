const fs = require("node:fs");
const path = require("node:path");
const { randomUUID } = require("node:crypto");

const pages = new Set([
  "dashboard",
  "launcher",
  "media",
  "energy",
  "settings",
  "steam",
  "obs",
  "discord",
  "console",
  "voice",
]);
function validPages(ids) {
  return (
    Array.isArray(ids) &&
    ids.length > 0 &&
    ids.every((id) => pages.has(id)) &&
    new Set(ids).size === ids.length
  );
}

function replaceJson(file, edit) {
  if (!fs.lstatSync(file).isFile())
    throw Error("El archivo local no es válido.");
  const original = fs.readFileSync(file, "utf8");
  const data = JSON.parse(original);
  const result = edit(data);
  const temp = file + "." + randomUUID() + ".tmp";
  try {
    fs.writeFileSync(temp, JSON.stringify(data, null, 2) + "\n", {
      flag: "wx",
      mode: 0o600,
    });
    if (fs.readFileSync(file, "utf8") !== original)
      throw Error("La configuración cambió. Vuelve a intentarlo.");
    fs.renameSync(temp, file);
  } finally {
    if (fs.existsSync(temp)) fs.unlinkSync(temp);
  }
  return result;
}

function pageLayout(file, ids) {
  if (!file) throw Error("Selecciona el config.json del agente.");
  if (ids === undefined) {
    const current = JSON.parse(fs.readFileSync(file, "utf8")).pages;
    return validPages(current) ? current : null;
  }
  if (!validPages(ids)) throw Error("Elige al menos una página válida.");
  return replaceJson(file, (config) => (config.pages = ids));
}

// The existing agent exposes POST and DELETE, but no PUT. Keep IDs and order
// when editing the local catalog. Never take a catalog file path from the UI.
function editShortcut(config, catalog, input) {
  if (!config) throw Error("Selecciona el config.json de este agente.");
  const file = path.join(path.dirname(config), "apps.json");
  const current = catalog.find((item) => item.id === input.id);
  if (!current) throw Error("El atajo ya no existe.");
  const name = input.name.trim();
  const target = input.path.trim();
  if (!name || name.length > 64 || !target || target.length > 260)
    throw Error("Nombre o ruta no válidos.");
  if (current.path !== target) {
    if (current.type === "script" || /\.(bat|cmd|ps1|py)$/i.test(target))
      throw Error("Para cambiar un script, agrégalo de nuevo con aprobación.");
    if (
      !path.isAbsolute(target) ||
      !fs.statSync(target, { throwIfNoEntry: false })?.isFile()
    )
      throw Error("Elige un archivo existente.");
  }
  return replaceJson(file, (items) => {
    const row = items.find((item) => item.id === current.id);
    if (
      !row ||
      row.name !== current.name ||
      row.path !== current.path ||
      (row.type ?? "app") !== current.type
    )
      throw Error(
        "El catálogo local cambió o pertenece a otro agente. Actualiza los atajos.",
      );
    if (
      items.some(
        (item) =>
          item.id !== row.id && item.name.toLowerCase() === name.toLowerCase(),
      )
    )
      throw Error("Ya existe un atajo con ese nombre.");
    row.name = name;
    row.path = target;
    if (/^#[0-9a-f]{6}$/i.test(input.color)) row.color = input.color;
    else delete row.color;
    row.icon = [...(input.icon || "").trim()].slice(0, 3).join("");
    return row;
  });
}
module.exports = { pageLayout, editShortcut };
