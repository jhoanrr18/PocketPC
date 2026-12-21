class AppItem {
  const AppItem({
    required this.id,
    required this.name,
    required this.path,
    required this.type,
  });

  final String id;
  final String name;
  final String path;
  final String type;

  factory AppItem.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final name = json['name'];
    final path = json['path'];
    final type = json['type'];
    if (id is! String || name is! String || path is! String || type is! String) {
      throw const FormatException('El PC devolvió una aplicación no válida.');
    }
    return AppItem(id: id, name: name, path: path, type: type);
  }
}
