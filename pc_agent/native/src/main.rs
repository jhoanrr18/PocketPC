//! Read source<TAB>path lines. Emit UTF-8 triples delimited by NUL.
//! Keep the filesystem walker in a separate process so a slow drive can time out.
use std::collections::HashSet;
use std::fs;
use std::io::{self, BufRead, Write};
use std::path::Path;

#[cfg(windows)]
fn reparse(meta: &fs::Metadata) -> bool {
    use std::os::windows::fs::MetadataExt;
    meta.file_attributes() & 0x400 != 0
}

#[cfg(not(windows))]
fn reparse(meta: &fs::Metadata) -> bool {
    meta.is_symlink()
}

fn manifest(file: &str, text: &str) -> Option<(String, String)> {
    let file = file.to_ascii_lowercase();
    let fallback = file.strip_prefix("appmanifest_")?.strip_suffix(".acf")?;
    let numeric = |s: &str| !s.is_empty() && s.bytes().all(|b| b.is_ascii_digit());
    if !numeric(fallback) {
        return None;
    }
    let mut fields = text.split('"');
    fields.next();
    let mut id = fallback;
    let mut name = None;
    while let Some(key) = fields.next() {
        let Some(gap) = fields.next() else { break };
        if !gap.trim().is_empty() {
            continue;
        }
        let Some(value) = fields.next() else { break };
        fields.next();
        if key.eq_ignore_ascii_case("appid") && numeric(value) && !value.starts_with('0') {
            id = value;
        } else if key.eq_ignore_ascii_case("name") && !value.is_empty() && name.is_none() {
            name = Some(value.to_owned());
        }
    }
    Some((id.to_owned(), name?))
}

fn scan(
    source: &str,
    root: &Path,
    out: &mut impl Write,
    seen: &mut HashSet<String>,
) -> io::Result<()> {
    let mut dirs = vec![root.to_path_buf()];
    while let Some(dir) = dirs.pop() {
        let Ok(entries) = fs::read_dir(dir) else {
            continue;
        };
        for entry in entries.flatten() {
            let Ok(meta) = entry.metadata() else { continue };
            if reparse(&meta) {
                continue;
            }
            let path = entry.path();
            if meta.is_dir() && matches!(source, "start_menu" | "scripts") {
                dirs.push(path);
                continue;
            }
            if !meta.is_file() {
                continue;
            }
            let ext = path
                .extension()
                .unwrap_or_default()
                .to_string_lossy()
                .to_ascii_lowercase();
            match source {
                "steam" if ext == "acf" => {
                    let Ok(text) = fs::read(&path) else { continue };
                    if let Some((id, name)) = manifest(
                        &entry.file_name().to_string_lossy(),
                        &String::from_utf8_lossy(&text),
                    ) {
                        if !name.contains('\0') && seen.insert(id.clone()) {
                            write!(out, "steam\0{id}\0{name}\0")?;
                        }
                    }
                    continue;
                }
                "desktop"
                    if matches!(
                        ext.as_str(),
                        "exe" | "lnk" | "url" | "bat" | "cmd" | "ps1" | "py" | "com" | "msc"
                    ) =>
                {
                    ()
                }
                "start_menu" if ext == "lnk" => (),
                "scripts" => (),
                _ => continue,
            }
            let Some(name) = path.file_stem().and_then(|s| s.to_str()) else {
                continue;
            };
            let Some(full) = path.to_str() else { continue };
            if seen.insert(full.to_lowercase()) {
                write!(out, "{source}\0{full}\0{name}\0")?;
            }
        }
    }
    Ok(())
}

fn main() -> io::Result<()> {
    let mut out = io::BufWriter::new(io::stdout().lock());
    let mut seen = HashSet::new();
    for line in io::stdin().lock().lines() {
        let line = line?;
        if let Some((source, path)) = line.split_once('\t') {
            scan(source, Path::new(path), &mut out, &mut seen)?;
        }
    }
    out.flush()
}

#[test]
fn steam_fields_and_fallback() {
    let file = "appmanifest_42.acf";
    let text = "\"AppState\"\n{\n\"appid\" \"77\"\n\"name\" \"Café\"\n}";
    assert_eq!(manifest(file, text), Some(("77".into(), "Café".into())));
    assert_eq!(manifest(file, "\"name\" \"Game\"").unwrap().0, "42");
    assert_eq!(manifest(file, "\"appid\" \"11\""), None);
}
