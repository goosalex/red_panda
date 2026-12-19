import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:red_panda/l10n/l10n.dart';
import 'package:red_panda/platform/compose_requests.dart';
import 'package:red_panda/platform/device.dart';
import 'package:red_panda/storage/note_store.dart';
import 'package:red_panda/ui/home_screen.dart';
import 'package:red_panda/ui/settings_screen.dart';

/// The Android app (issue #21): iOS-only parts hidden, share target, tiles.
void main() {
  late Directory dir;
  late NoteStore store;
  late List<MethodCall> calls;
  Map<String, Object?>? shared;

  setUp(() async {
    Device.isAndroid = true;
    dir = Directory.systemTemp.createTempSync('red_panda_android');
    store = await NoteStore.at(dir);
    calls = [];
    shared = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ComposeRequests.channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'takeShared':
          final s = shared;
          shared = null;
          return s;
        case 'takeCompose' || 'takeBasket':
          return false;
      }
      // Phases not built yet answer like the Android side does today.
      throw MissingPluginException();
    });
  });

  tearDown(() {
    Device.isAndroid = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ComposeRequests.channel, null);
    dir.deleteSync(recursive: true);
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: appLocales,
      locale: const Locale('en'),
      home: home,
    ));
    await settle(tester);
  }

  Future<void> ping() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
        ComposeRequests.channel.name,
        ComposeRequests.channel.codec.encodeMethodCall(const MethodCall('compose')),
        (_) {},
      );

  testWidgets('home: no mic button, Android empty-list hint', (tester) async {
    await pump(tester, HomeScreen(store: store));
    expect(find.byIcon(Icons.mic), findsNothing);
    expect(find.byIcon(Icons.add), findsOneWidget);
    expect(find.textContaining('Quick Settings'), findsOneWidget);
  });

  testWidgets('shared text: pick items, add them in order', (tester) async {
    await pump(tester, HomeScreen(store: store));
    shared = {'text': 'Groceries:\n- apples\n- pears\n- plums'};
    await ping();
    await settle(tester);
    expect(find.text('Add to Red Panda'), findsOneWidget);
    expect(find.text('Add 3 items'), findsOneWidget);

    await tester.tap(find.text('pears'));
    await tester.pump();
    await tester.tap(find.text('Add 2 items'));
    await settle(tester);

    final notes = await tester.runAsync(store.loadAll);
    notes!.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    expect(notes.map((n) => n.text), ['apples', 'plums']);
  });

  testWidgets('shared link becomes one item with its title', (tester) async {
    shared = {'text': 'https://example.com/a', 'subject': 'A good read'};
    await pump(tester, HomeScreen(store: store));
    expect(find.text('A good read https://example.com/a'), findsOneWidget);
  });

  testWidgets('settings: no iCloud, reminders or leave basket rows; Android quick capture', (tester) async {
    await pump(tester, SettingsScreen(store: store));
    expect(find.text('iCloud sync'), findsNothing);
    expect(find.text('Leave basket'), findsNothing);
    expect(find.text('Quick Settings, share…'), findsOneWidget);

    await tester.tap(find.text('Quick capture'));
    await settle(tester);
    expect(find.text('Quick Settings tiles'), findsOneWidget);
    expect(find.text('Siri'), findsNothing);

    await tester.tap(find.text("Panda's basket"));
    await tester.pump();
    final add = calls.where((c) => c.method == 'addTile').single;
    expect(add.arguments, {'tile': 'basket'});
  });
}
