import 'model.dart';

List<Agent> alphabetically(Iterable<Agent> agents) {
  final ranked = agents.indexed.toList()
    ..sort((a, b) {
      final label = a.$2.label.toLowerCase().compareTo(
        b.$2.label.toLowerCase(),
      );
      if (label != 0) return label;
      return a.$1.compareTo(b.$1);
    });
  return [for (final (_, agent) in ranked) agent];
}
