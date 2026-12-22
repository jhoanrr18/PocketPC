class ProcessInfo {
  const ProcessInfo({
    required this.pid,
    required this.name,
    required this.cpu,
    required this.ramMb,
  });

  final int pid;
  final String name;
  final double cpu;
  final double ramMb;

  factory ProcessInfo.fromJson(Map<String, dynamic> json) {
    final pid = json['pid'];
    final name = json['name'];
    final cpu = json['cpu'];
    final ramMb = json['ram_mb'];
    if (pid is! int || name is! String || cpu is! num || ramMb is! num) {
      throw const FormatException('El PC devolvió un proceso no válido.');
    }
    return ProcessInfo(
      pid: pid,
      name: name,
      cpu: cpu.toDouble(),
      ramMb: ramMb.toDouble(),
    );
  }
}
