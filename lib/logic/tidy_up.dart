import '../models/note.dart';

/// The morning tidy-up: when Red Panda opens, ticked items from before today
/// are deleted (their ticks stay in the score, see TickLog).
///
/// The on/off choice is shared by all the user's devices through iCloud
/// (shared_settings.json), so that switching it off on one device is never
/// overtaken by another device that still has "on".

/// The synced tidy-up choice. Written only when the user decides, never as a
/// default, so a fresh device can't overwrite another device's answer.
class TidySetting {
  const TidySetting({required this.on, required this.decidedAt});

  final bool on;
  final DateTime decidedAt;

  factory TidySetting.fromJson(Map<String, dynamic> j) =>
      TidySetting(on: j['clearTickedDaily'] as bool, decidedAt: DateTime.parse(j['decidedAt'] as String));

  static TidySetting? tryParse(Map<String, dynamic>? j) {
    if (j == null || j['clearTickedDaily'] is! bool) return null;
    try {
      return TidySetting.fromJson(j);
    } catch (_) {
      return TidySetting(on: j['clearTickedDaily'] as bool, decidedAt: DateTime.fromMillisecondsSinceEpoch(0));
    }
  }

  Map<String, dynamic> toJson() => {'clearTickedDaily': on, 'decidedAt': decidedAt.toUtc().toIso8601String()};
}

/// Whether this device has to ask before the first tidy-up (stored per
/// device in settings.json).
enum TidyIntro {
  /// Red Panda was in use before the tidy-up existed: ask once.
  ask,

  /// Fresh install: the tidy-up is simply on.
  none,
}

/// Ticked items from before today (local time), oldest first.
List<Note> ticksToClear(Iterable<Note> notes, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  return notes.where((n) => n.doneAt != null && n.doneAt!.toLocal().isBefore(today)).toList()
    ..sort((a, b) => a.doneAt!.compareTo(b.doneAt!));
}

enum TidyAction {
  /// Nothing to do (off, or nothing to clear).
  none,

  /// Delete [ticksToClear].
  clear,

  /// Show the first-run sheet.
  ask,
}

/// What to do on opening, once the synced choice is known for sure.
///
/// [shared] is the synced choice (null: nobody decided yet), [intro] this
/// device's first-run state, [localSince] when this device first saw the
/// tidy-up. Without a decision, a fresh install tidies up by default, but
/// asks when there are ticked items from before it was installed: those came
/// from another device of a user who hasn't answered yet.
TidyAction decideTidy({
  required TidySetting? shared,
  required TidyIntro intro,
  required DateTime? localSince,
  required List<Note> notes,
  required DateTime now,
}) {
  final old = ticksToClear(notes, now);
  if (old.isEmpty) return TidyAction.none;
  if (shared != null) return shared.on ? TidyAction.clear : TidyAction.none;
  if (intro == TidyIntro.ask) return TidyAction.ask;
  final since = localSince;
  if (since != null && old.any((n) => n.doneAt!.isBefore(since))) return TidyAction.ask;
  return TidyAction.clear;
}
