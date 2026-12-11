import '../models/note.dart';
import '../platform/clock.dart';
import 'tick_log.dart';

/// Gentle progress: streak of consecutive days with at least one tick,
/// today's count, and an XP/level bar. Derived from the ticked notes plus
/// the ticks of deleted notes ([TickLog]), so deleting a ticked item keeps
/// the score; unticking an item that still exists lowers it.
class Progress {
  const Progress({required this.streakDays, required this.tickedToday, required this.xp});

  static const xpPerTick = 10;
  static const xpPerLevel = 100;
  static const milestones = [3, 7, 30];

  final int streakDays;
  final int tickedToday;
  final int xp;

  int get level => xp ~/ xpPerLevel + 1;
  double get levelFraction => (xp % xpPerLevel) / xpPerLevel;
  bool get isMilestone => milestones.contains(streakDays);

  factory Progress.from(List<Note> notes, {TickLog retired = const TickLog(), DateTime? now}) {
    now ??= clockNow();
    // Ticks per local day.
    final perDay = <DateTime, int>{};
    void add(DateTime day, int n) => perDay[day] = (perDay[day] ?? 0) + n;

    final live = <String>{};
    for (final n in notes) {
      final d = n.doneAt?.toLocal();
      if (d == null) continue;
      live.add(n.id);
      add(DateTime(d.year, d.month, d.day), 1);
    }
    for (final e in retired.ids.entries) {
      final day = TickLog.parseDay(e.key);
      if (day == null) continue;
      final n = e.value.where((id) => !live.contains(id)).length;
      if (n > 0) add(day, n);
    }
    for (final e in retired.counts.entries) {
      final day = TickLog.parseDay(e.key);
      if (day != null && e.value > 0) add(day, e.value);
    }

    final today = DateTime(now.year, now.month, now.day);
    // A streak survives until the end of today even if nothing is ticked yet.
    var cursor = perDay.containsKey(today) ? today : DateTime(today.year, today.month, today.day - 1);
    var streak = 0;
    while (perDay.containsKey(cursor)) {
      streak++;
      cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
    }
    final ticked = perDay.values.fold(0, (a, b) => a + b);
    return Progress(streakDays: streak, tickedToday: perDay[today] ?? 0, xp: ticked * xpPerTick);
  }
}
