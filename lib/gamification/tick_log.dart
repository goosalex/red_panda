import '../models/note.dart';

/// Ticks of items that were deleted after they were ticked, so deleting a
/// ticked item (by hand or by the morning tidy-up) keeps the streak, today's
/// count and XP. Stored in panda_state.json next to the bamboo.
///
/// Recent days keep the item ids, so an item counted here and still in the
/// list (undo, or brought back by iCloud) counts once. Days older than
/// [keepIdsDays] only keep their count.
class TickLog {
  const TickLog({this.ids = const {}, this.counts = const {}});

  static const keepIdsDays = 60;

  /// Local day (`yyyy-mm-dd`) → ids of deleted items ticked that day.
  final Map<String, Set<String>> ids;

  /// Local day → number of deleted items ticked that day (older days).
  final Map<String, int> counts;

  bool get isEmpty => ids.isEmpty && counts.isEmpty;

  static String dayKey(DateTime d) {
    final l = d.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${l.year}-${two(l.month)}-${two(l.day)}';
  }

  static DateTime? parseDay(String key) {
    final p = key.split('-');
    if (p.length != 3) return null;
    final y = int.tryParse(p[0]), m = int.tryParse(p[1]), d = int.tryParse(p[2]);
    return y == null || m == null || d == null ? null : DateTime(y, m, d);
  }

  /// Records the ticks of [notes] (open ones are ignored), then folds days
  /// older than [keepIdsDays] before [now] into counts.
  TickLog retire(Iterable<Note> notes, {required DateTime now}) => retireTicks([
    for (final n in notes)
      if (n.doneAt != null) (n.id, n.doneAt!),
  ], now: now);

  TickLog retireTicks(Iterable<(String, DateTime)> ticks, {required DateTime now}) {
    final next = {
      for (final e in ids.entries) e.key: {...e.value},
    };
    final nextCounts = {...counts};
    for (final (id, doneAt) in ticks) {
      final key = dayKey(doneAt);
      if (nextCounts.containsKey(key) && !next.containsKey(key)) {
        // Day already folded: ids are no longer kept there, only the count.
        nextCounts[key] = nextCounts[key]! + 1;
        continue;
      }
      (next[key] ??= <String>{}).add(id);
    }
    return TickLog(ids: next, counts: nextCounts).fold(now);
  }

  /// Forgets [id] again (undo of a delete).
  TickLog restore(String id) {
    final next = <String, Set<String>>{};
    for (final e in ids.entries) {
      final rest = e.value.where((x) => x != id).toSet();
      if (rest.isNotEmpty) next[e.key] = rest;
    }
    return TickLog(ids: next, counts: counts);
  }

  TickLog fold(DateTime now) {
    final cut = DateTime(now.year, now.month, now.day - keepIdsDays);
    final keep = <String, Set<String>>{};
    final folded = {...counts};
    for (final e in ids.entries) {
      final day = parseDay(e.key);
      if (day != null && day.isBefore(cut)) {
        folded[e.key] = (folded[e.key] ?? 0) + e.value.length;
      } else {
        keep[e.key] = e.value;
      }
    }
    return TickLog(ids: keep, counts: folded);
  }

  factory TickLog.fromJson(Map<String, dynamic>? j) {
    if (j == null) return const TickLog();
    final ids = <String, Set<String>>{};
    final rawIds = j['ids'];
    if (rawIds is Map) {
      for (final e in rawIds.entries) {
        if (e.key is String && e.value is List) ids[e.key as String] = (e.value as List).whereType<String>().toSet();
      }
    }
    final counts = <String, int>{};
    final rawCounts = j['counts'];
    if (rawCounts is Map) {
      for (final e in rawCounts.entries) {
        if (e.key is String && e.value is int) counts[e.key as String] = e.value as int;
      }
    }
    return TickLog(ids: ids, counts: counts);
  }

  Map<String, dynamic> toJson() => {
    'ids': {for (final e in ids.entries) e.key: e.value.toList()..sort()},
    'counts': counts,
  };
}
