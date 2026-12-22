/// Elemento lanzable devuelto por el agente: un programa instalado
/// (`/programs`), un script o una entrada del explorador (`/browse`).
class ProgramInfo {
  const ProgramInfo({
    required this.name,
    required this.path,
    required this.type,
    this.ext = '',
    this.source = '',
    this.isDir = false,
  });

  final String name;
  final String path;

  /// `app`, `script` o `dir`.
  final String type;
  final String ext;

  /// Origen del programa: `menu_inicio`, `escritorio` o `scripts`.
  final String source;
  final bool isDir;

  factory ProgramInfo.fromJson(Map<String, dynamic> json) {
    final name = json['name'];
    final path = json['path'];
    final type = json['type'];
    final ext = json['ext'];
    final source = json['source'];
    final isDir = json['is_dir'];
    if (name is! String ||
        path is! String ||
        type is! String ||
        (ext != null && ext is! String) ||
        (source != null && source is! String) ||
        (isDir != null && isDir is! bool)) {
      throw const FormatException('El PC devolvió un programa no válido.');
    }
    return ProgramInfo(
      name: name,
      path: path,
      type: type,
      ext: ext as String? ?? '',
      source: source as String? ?? '',
      isDir: isDir as bool? ?? false,
    );
  }
}

/// Resultado de explorar una carpeta en el PC mediante `/browse`.
class BrowseResult {
  const BrowseResult({
    required this.path,
    required this.parent,
    required this.entries,
  });

  final String path;
  final String? parent;
  final List<ProgramInfo> entries;

  factory BrowseResult.fromJson(Map<String, dynamic> json) {
    final path = json['path'];
    final parent = json['parent'];
    final entries = json['entries'];
    if (path is! String ||
        (parent != null && parent is! String) ||
        entries is! List) {
      throw const FormatException('El PC devolvió una carpeta no válida.');
    }
    return BrowseResult(
      path: path,
      parent: parent as String?,
      entries: entries.map((item) {
        if (item is! Map) {
          throw const FormatException(
            'El PC devolvió un archivo no válido.',
          );
        }
        return ProgramInfo.fromJson(Map<String, dynamic>.from(item));
      }).toList(),
    );
  }
}
