import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_pc_mobile/models/stats_history.dart';

void main() {
  test('keeps only the newest maxPoints samples', () {
    final history = StatsHistory(maxPoints: 4);

    for (var index = 0; index < 7; index++) {
      history.add(cpu: index.toDouble(), ram: (index + 10).toDouble());
    }

    expect(history.points, hasLength(4));
    expect(history.points.first.cpu, 3);
    expect(history.points.last.cpu, 6);
    expect(history.points.first.ram, 13);
  });

  test('dashboard history retains the newest 60 samples', () {
    final history = StatsHistory();

    for (var index = 0; index < 65; index++) {
      history.add(cpu: index.toDouble(), ram: index.toDouble());
    }

    expect(history.points, hasLength(60));
    expect(history.points.first.cpu, 5);
    expect(history.points.last.cpu, 64);
  });

  test('clear removes the retained samples', () {
    final history = StatsHistory();
    history.add(cpu: 20, ram: 40);

    history.clear();

    expect(history.points, isEmpty);
  });
}
