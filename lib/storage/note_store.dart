import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../gamification/bamboo.dart';
import '../gamification/tick_log.dart';
import '../logic/tidy_up.dart';
import '../models/app_settings.dart';
import '../models/category.dart';
import '../models/note.dart';
import '../platform/clock.dart';

/// Reads and writes notes in the shared App Group container, so notes saved
/// by the Lock Screen / Action Button intents (Swift) show up here.
///
/// Besides notes/: categories.json (clouds), settings.json (preferences, per
/// device), shared_settings.json (the morning tidy-up choice, synced) and
/// panda_state.json (bamboo stash and the ticks of deleted items).
class NoteStore {
  NoteStore._(this.root);

  static const _channel = MethodChannel('red_panda/app_group');

  final Directory root;

  /// Called after notes, categories or the bamboo stash changed on disk
  /// (iCloud sync picks the change up).
  void Function()? onChanged;
  Directory get _notesDir => Directory('${root.path}/notes');
  Directory get audioDir => Directory('${root.path}/audio');
  File get _categoriesFile => File('${root.path}/categories.json');
  File get _settingsFile => File('${root.path}/settings.json');
  File get _stateFile => File('${root.path}/panda_state.json');
  File get _sharedSettingsFile => File('${root.path}/shared_settings.json');

  /// Uses the App Group container on iOS; falls back to the app's documents
  /// folder (tests, simulator without entitlements).
  static Future<NoteStore> open() async {
    String? path;
    try {
      path = await _channel.invokeMethod<String>('containerPath');
    } on MissingPluginException {
      path = null;
    } on PlatformException {
      path = null;
    }
    path ??= (await getApplicationDocumentsDirectory()).path;
    return NoteStore.at(Directory(path));
  }

  static Future<NoteStore> at(Directory dir) async {
    final store = NoteStore._(dir);
    await store._notesDir.create(recursive: true);
    await store.audioDir.create(recursive: true);
    return store;
  }

  Future<List<Note>> loadAll() async {
    final notes = <Note>[];
    await for (final f in _notesDir.list()) {
      if (f is! File || !f.path.endsWith('.json')) continue;
      try {
        notes.add(Note.fromJson(jsonDecode(await f.readAsString()) as Map<String, dynamic>));
      } catch (_) {
        // Half-written or corrupt file: skip, never crash the list.
      }
    }
    notes.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return notes;
  }

  Future<void> save(Note note) async {
    await _writeJson(File('${_notesDir.path}/${note.id}.json'), note.toJson());
    onChanged?.call();
  }

  Future<void> saveAll(Iterable<Note> notes) async {
    for (final n in notes) {
      await save(n);
    }
  }

  Future<void> delete(Note note, {bool keepAudio = false}) async {
    final f = File('${_notesDir.path}/${note.id}.json');
    if (await f.exists()) await f.delete();
    if (!keepAudio && note.audioFile != null) {
      final a = File('${audioDir.path}/${note.audioFile}');
      if (await a.exists()) await a.delete();
    }
    onChanged?.call();
  }

  Future<Note> addText(String text, {DateTime? dueAt, String? categoryId}) async {
    final note = Note(
      id: newId(),
      createdAt: clockNow(),
      kind: NoteKind.text,
      text: text,
      dueAt: dueAt,
      categoryId: categoryId,
    );
    await save(note);
    return note;
  }

  Future<List<Category>> loadCategories() async {
    final j = await _readJson(_categoriesFile);
    final list = (j?['categories'] as List?) ?? const [];
    return [
      for (final c in list)
        if (c is Map<String, dynamic>) Category.fromJson(c),
    ];
  }

  Future<void> saveCategories(List<Category> categories) async {
    await _writeJson(_categoriesFile, {'categories': [for (final c in categories) c.toJson()]});
    onChanged?.call();
  }

  Future<AppSettings> loadSettings() async {
    final j = await _readJson(_settingsFile);
    return j == null ? const AppSettings() : AppSettings.fromJson(j);
  }

  Future<void> saveSettings(AppSettings s) => _writeJson(_settingsFile, s.toJson());

  Future<BambooWallet> loadWallet() async {
    final j = await _readJson(_stateFile);
    return j == null ? const BambooWallet() : BambooWallet.fromJson(j);
  }

  /// Writes the bamboo into panda_state.json, keeping the tick log.
  Future<void> saveWallet(BambooWallet w) => _updateState(w.toJson());

  /// Ticks of deleted items (kept in panda_state.json).
  Future<TickLog> loadTickLog() async {
    final j = await _readJson(_stateFile);
    final t = j?['retiredTicks'];
    return TickLog.fromJson(t is Map<String, dynamic> ? t : null);
  }

  Future<void> saveTickLog(TickLog t) => _updateState({'retiredTicks': t.toJson()});

  /// Keeps [ticks] (note id, doneAt) in the score: their notes are deleted.
  Future<void> retireTicks(Iterable<(String, DateTime)> ticks) async {
    if (ticks.isEmpty) return;
    final log = await loadTickLog();
    await saveTickLog(log.retireTicks(ticks, now: clockNow()));
  }

  /// Undo of a delete: the item is back and counts itself again.
  Future<void> restoreTick(String id) async => saveTickLog((await loadTickLog()).restore(id));

  /// Deletes ticked [notes] for good (and their recordings), keeping their
  /// ticks in the score. Open notes are left alone.
  Future<void> deleteTicked(Iterable<Note> notes) async {
    final list = notes.where((n) => n.isDone).toList();
    if (list.isEmpty) return;
    await retireTicks([for (final n in list) (n.id, n.doneAt!)]);
    for (final n in list) {
      await delete(n);
    }
  }

  Future<void> _updateState(Map<String, dynamic> part) async {
    final j = await _readJson(_stateFile) ?? <String, dynamic>{};
    await _writeJson(_stateFile, {...j, ...part});
    onChanged?.call();
  }

  /// The synced tidy-up choice; null until the user decided on any device.
  Future<TidySetting?> loadTidySetting() async => TidySetting.tryParse(await _readJson(_sharedSettingsFile));

  Future<void> saveTidySetting(TidySetting t) async {
    await _writeJson(_sharedSettingsFile, t.toJson());
    onChanged?.call();
  }

  /// Whether Red Panda was used on this device before: anything ticked, or
  /// bamboo spent or earned.
  Future<bool> hasPriorUse() async {
    if (await _stateFile.exists()) return true;
    return (await loadAll()).any((n) => n.isDone);
  }

  Future<Map<String, dynamic>?> _readJson(File f) async {
    try {
      if (!await f.exists()) return null;
      return jsonDecode(await f.readAsString()) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeJson(File f, Map<String, dynamic> json) async {
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode(json), flush: true);
    await tmp.rename(f.path);
  }

  static String newId() {
    final r = Random.secure();
    final bytes = List<int>.generate(8, (_) => r.nextInt(256));
    return '${DateTime.now().millisecondsSinceEpoch}-${bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join()}';
  }
}
