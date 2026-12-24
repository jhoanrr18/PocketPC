const { test } = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const { pageLayout, editShortcut } = require("../electron/catalog.cjs");

function fixture(t) {
  const dir = fs.mkdtempSync(path.join(__dirname, "catalog-test-"));
  const config = path.join(dir, "config.json");
  const catalog = path.join(dir, "apps.json");
  const items = [
    { id: "calc", type: "app", name: "Calculator", path: "calc.exe" },
    { id: "notes", type: "app", name: "Notepad", path: "notepad.exe" },
  ];
  fs.writeFileSync(
    config,
    JSON.stringify({ port: 8000, token: "fixture", host: "0.0.0.0" }),
  );
  fs.writeFileSync(catalog, JSON.stringify(items));
  t.after(() => {
    fs.unlinkSync(config);
    fs.unlinkSync(catalog);
    fs.rmdirSync(dir);
  });
  return { config, catalog, items };
}
test("the ordered page list is saved without changing connection settings", (t) => {
  const { config } = fixture(t);
  const pages = [
    "steam",
    "launcher",
    "console",
    "obs",
    "discord",
    "voice",
    "dashboard",
    "settings",
    "energy",
    "media",
  ];
  assert.equal(pageLayout(config), null);
  pageLayout(config, pages);
  assert.deepEqual(pageLayout(config), pages);
  for (const invalid of [[], ["other"], ["voice", "voice"]])
    assert.throws(() => pageLayout(config, invalid));
  assert.deepEqual(JSON.parse(fs.readFileSync(config, "utf8")), {
    port: 8000,
    token: "fixture",
    host: "0.0.0.0",
    pages,
  });
});
test("editing preserves IDs, order and other apps and rejects stale records", (t) => {
  const { config, catalog, items } = fixture(t);
  const next = {
    ...items[0],
    name: "Calculadora",
    color: "#123456",
    icon: "C",
  };
  assert.throws(() =>
    editShortcut(config, items, { ...next, name: "Notepad" }),
  );
  assert.throws(() =>
    editShortcut(config, items, { ...next, path: "bad.ps1" }),
  );
  editShortcut(config, items, next);
  assert.throws(() => editShortcut(config, items, next));
  assert.deepEqual(JSON.parse(fs.readFileSync(catalog, "utf8")), [
    next,
    items[1],
  ]);
});
