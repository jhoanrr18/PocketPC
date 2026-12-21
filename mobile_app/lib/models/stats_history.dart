class StatsPoint {
  const StatsPoint({required this.cpu, required this.ram});

  final double cpu;
  final double ram;
}

class StatsHistory {
  StatsHistory({this.maxPoints = 60})
    : assert(maxPoints > 0),
      _buffer = List<StatsPoint?>.filled(maxPoints, null);

  final int maxPoints;
  final List<StatsPoint?> _buffer;
  int _nextIndex = 0;
  int _count = 0;

  List<StatsPoint> get points {
    final start = (_nextIndex - _count + maxPoints) % maxPoints;
    return List.unmodifiable(
      List.generate(_count, (index) => _buffer[(start + index) % maxPoints]!),
    );
  }

  void add({required double cpu, required double ram}) {
    _buffer[_nextIndex] = StatsPoint(cpu: cpu, ram: ram);
    _nextIndex = (_nextIndex + 1) % maxPoints;
    if (_count < maxPoints) _count++;
  }

  void clear() {
    _buffer.fillRange(0, maxPoints, null);
    _nextIndex = 0;
    _count = 0;
  }
}
