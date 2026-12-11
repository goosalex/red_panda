import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:red_panda/gamification/bamboo.dart';
import 'package:red_panda/gamification/progress.dart';
import 'package:red_panda/gamification/tick_log.dart';
import 'package:red_panda/logic/tidy_up.dart';
import 'package:red_panda/models/note.dart';
import 'package:red_panda/storage/cloud_sync.dart';
import 'package:red_panda/storage/note_store.dart';

Note _note(String id, {DateTime? done}) =>
    Note(id: id, createdAt: DateTime(2026, 11, 1), kind: NoteKind.text, text: id, doneAt: done);

void main() {
  final now = DateTime(2026, 12, 11, 9);
  final yesterday = DateTime(2026, 12, 10, 18);
  final twoDaysAgo = DateTime(2026, 12, 9, 12);

  group('deleting a ticked item keeps the score', () {
    test('streak, today and XP stay', () {
      final notes = [_note('a', done: twoDaysAgo), _note('b', done: yesterday), _note('c', done: now)];
      final before = Progress.from(notes, now: now);
      expect((before.streakDays, before.tickedToday, before.xp), (3, 1, 30));

      // Delete b and c (ticked): their ticks move to the log.
      final log = const TickLog().retire([notes[1], notes[2]], now: now);
      final after = Progress.from([notes[0]], retired: log, now: now);
      expect((after.streakDays, after.tickedToday, after.xp), (3, 1, 30));
    });

    test('an item both in the list and in the log counts once', () {
      final n = _note('a', done: now);
      final log = const TickLog().retire([n], now: now);
      expect(Progress.from([n], retired: log, now: now).xp, 10);
    });

    test('undo forgets the retired tick again', () {
      final n = _note('a', done: now);
      final log = const TickLog().retire([n], now: now).restore('a');
      expect(log.isEmpty, isTrue);
      expect(Progress.from([n], retired: log, now: now).xp, 10);
    });

    test('unticking an item that still exists lowers the score', () {
      final n = _note('a', done: now);
      expect(Progress.from([n], now: now).xp, 10);
      expect(Progress.from([_note('a')], now: now).xp, 0);
    });

    test('old days keep their count, not their ids', () {
      final old = DateTime(2026, 8, 1, 10);
      final log = const TickLog().retire([_note('a', done: old), _note('b', done: old)], now: now);
      expect(log.ids, isEmpty);
      expect(log.counts, {'2026-08-01': 2});
      expect(Progress.from(const [], retired: log, now: now).xp, 20);
      // One more from that day: counted too.
      final more = log.retire([_note('c', done: old)], now: now);
      expect(more.counts, {'2026-08-01': 3});
    });

    test('JSON round trip', () {
      final log = const TickLog().retire([_note('a', done: now), _note('b', done: DateTime(2026, 8, 1))], now: now);
      final back = TickLog.fromJson(jsonDecode(jsonEncode(log.toJson())) as Map<String, dynamic>);
      expect(back.ids, log.ids);
      expect(back.counts, log.counts);
    });
  });

  group('store', () {
    late Directory dir;
    late NoteStore store;
    setUp(() async {
      dir = Directory.systemTemp.createTempSync('red_panda_tidy');
      store = await NoteStore.at(dir);
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('deleteTicked removes the notes and keeps ticks and bamboo', () async {
      await store.saveWallet(const BambooWallet(balance: 7));
      final a = _note('a', done: yesterday);
      final b = _note('b');
      await store.saveAll([a, b]);

      await store.deleteTicked([a, b]); // open b is left alone
      expect((await store.loadAll()).map((n) => n.id), ['b']);
      expect((await store.loadTickLog()).ids, {
        '2026-12-10': {'a'},
      });
      expect((await store.loadWallet()).balance, 7, reason: 'wallet and log share panda_state.json');

      await store.saveWallet(const BambooWallet(balance: 5));
      expect((await store.loadTickLog()).ids, {
        '2026-12-10': {'a'},
      }, reason: 'saving bamboo keeps the log');
    });

    test('the tidy-up choice is stored apart from the device settings', () async {
      expect(await store.loadTidySetting(), isNull);
      await store.saveTidySetting(TidySetting(on: false, decidedAt: now));
      final t = await store.loadTidySetting();
      expect(t!.on, isFalse);
      expect(t.decidedAt.isAtSameMomentAs(now), isTrue);
      expect(File('${dir.path}/shared_settings.json').existsSync(), isTrue);
      expect(CloudSync.tracks('shared_settings.json'), isTrue);
    });

    test('prior use: anything ticked or any bamboo state', () async {
      expect(await store.hasPriorUse(), isFalse);
      await store.save(_note('a'));
      expect(await store.hasPriorUse(), isFalse, reason: 'open items alone: fresh install');
      await store.save(_note('b', done: now));
      expect(await store.hasPriorUse(), isTrue);
    });
  });

  group('what to tidy', () {
    test('ticked before today, oldest first; today and open stay', () {
      final notes = [_note('t', done: now), _note('y', done: yesterday), _note('o'), _note('d', done: twoDaysAgo)];
      expect(ticksToClear(notes, now).map((n) => n.id), ['d', 'y']);
    });

    TidyAction decide({TidySetting? shared, TidyIntro intro = TidyIntro.none, DateTime? since, List<Note>? notes}) =>
        decideTidy(
          shared: shared,
          intro: intro,
          localSince: since,
          notes: notes ?? [_note('y', done: yesterday)],
          now: now,
        );

    test('nothing to clear: nothing to do or ask', () {
      expect(
        decide(
          intro: TidyIntro.ask,
          notes: [_note('t', done: now)],
        ),
        TidyAction.none,
      );
    });

    test('the synced choice wins', () {
      expect(
        decide(
          shared: TidySetting(on: true, decidedAt: now),
          intro: TidyIntro.ask,
        ),
        TidyAction.clear,
      );
      expect(decide(shared: TidySetting(on: false, decidedAt: now)), TidyAction.none);
    });

    test('used before the update: ask first', () {
      expect(decide(intro: TidyIntro.ask), TidyAction.ask);
    });

    test('fresh install: on by default', () {
      expect(decide(since: twoDaysAgo), TidyAction.clear);
    });

    test('fresh install with older ticks from another device: ask', () {
      expect(decide(since: DateTime(2026, 12, 10, 20)), TidyAction.ask);
    });
  });

  group('the synced choice comes first', () {
    late Directory tmp;
    late Directory phone;
    late Directory cloud;
    setUp(() {
      tmp = Directory.systemTemp.createTempSync('red_panda_tidy_cloud');
      phone = Directory('${tmp.path}/phone')..createSync();
      cloud = Directory('${tmp.path}/cloud')..createSync();
    });
    tearDown(() => tmp.deleteSync(recursive: true));

    test('choice still downloading: not trusted', () async {
      final store = await NoteStore.at(phone);
      final c = CloudSyncController(store, locate: () async => cloud.path);
      File('${cloud.path}/.shared_settings.json.icloud').writeAsStringSync('placeholder');
      expect((await c.settle(enabled: true)).trusted, isFalse);

      // Downloaded: trusted, and this device has the other device's "off".
      File('${cloud.path}/.shared_settings.json.icloud').deleteSync();
      File('${cloud.path}/shared_settings.json')
          .writeAsStringSync(jsonEncode(TidySetting(on: false, decidedAt: now).toJson()));
      expect((await c.settle(enabled: true)).trusted, isTrue);
      expect((await store.loadTidySetting())!.on, isFalse);
    });

    test('sync failed: not trusted; signed out or sync off: trusted', () async {
      final store = await NoteStore.at(phone);
      expect(
        (await CloudSyncController(store, locate: () async => throw StateError('x')).settle(enabled: true)).trusted,
        isFalse,
      );
      expect((await CloudSyncController(store, locate: () async => null).settle(enabled: true)).trusted, isTrue);
      expect((await CloudSyncController(store, locate: () async => cloud.path).settle(enabled: false)).trusted, isTrue);
    });

    test('a ticked item deleted on another device keeps its tick here', () async {
      final store = await NoteStore.at(phone);
      final c = CloudSyncController(store, locate: () async => cloud.path);
      await store.saveAll([_note('a', done: yesterday), _note('b')]);
      await c.run(enabled: true);

      // The other device tidied up: both gone from iCloud.
      File('${cloud.path}/notes/a.json').deleteSync();
      File('${cloud.path}/notes/b.json').deleteSync();
      await c.run(enabled: true);
      expect(await store.loadAll(), isEmpty);
      expect((await store.loadTickLog()).ids, {
        '2026-12-10': {'a'},
      }, reason: 'open b had no tick');
    });
  });
}
