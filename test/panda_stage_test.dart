import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:red_panda/ui/panda/panda_clip.dart';
import 'package:red_panda/ui/panda/panda_stage.dart';

void main() {
  // Without [cheerAsset] the stage celebrates with the drawn excited pose.
  Widget host(PandaStageController c, {bool reduceMotion = false, String? cheerAsset, String? wakeAsset}) => MediaQuery(
        data: MediaQueryData(disableAnimations: reduceMotion),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Column(children: [
            PandaStage(
              key: const Key('stage'),
              controller: c,
              restingHeight: 150,
              celebrationHeight: 320,
              cheerAsset: cheerAsset,
              wakeAsset: wakeAsset,
            ),
            const Expanded(child: SizedBox()),
          ]),
        ),
      );

  double stageHeight(WidgetTester t) => t.getSize(find.byKey(const Key('stage'))).height;

  testWidgets('celebrate grows the stage, then returns to resting height', (tester) async {
    final c = PandaStageController();
    await tester.pumpWidget(host(c));
    expect(stageHeight(tester), 150);
    expect(c.isCelebrating, isFalse);

    c.celebrate();
    await tester.pump();
    expect(c.isCelebrating, isTrue);
    await tester.pump(const Duration(milliseconds: 600));
    expect(stageHeight(tester), greaterThan(150));
    expect(stageHeight(tester), closeTo(320, 0.5));

    // A second call mid-celebration extends it without a jump in height.
    c.celebrate();
    await tester.pump(const Duration(milliseconds: 16));
    expect(stageHeight(tester), closeTo(320, 0.5));

    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(stageHeight(tester), 150);
    expect(c.isCelebrating, isFalse);
  });

  testWidgets('reduced motion swaps the pose without resizing', (tester) async {
    final c = PandaStageController();
    await tester.pumpWidget(host(c, reduceMotion: true));
    c.celebrate();
    await tester.pump(const Duration(milliseconds: 300));
    expect(stageHeight(tester), 150);
    expect(c.isCelebrating, isTrue);
    await tester.pump(const Duration(seconds: 2));
    expect(c.isCelebrating, isFalse);
  });

  Iterable<PandaPose> shownPoses(WidgetTester t) => t
      .widgetList<CustomPaint>(find.byType(CustomPaint))
      .map((w) => w.painter)
      .whereType<PandaPainter>()
      .map((p) => p.pose);

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('poses follow typing, idle pose and celebration', (tester) async {
    final c = PandaStageController();
    await tester.pumpWidget(host(c));
    expect(shownPoses(tester), [PandaPose.sleeping]);

    c.startTyping();
    await settle(tester);
    expect(shownPoses(tester), [PandaPose.curious]);

    c.stopTyping();
    c.idlePose = PandaPose.sad;
    await settle(tester);
    expect(shownPoses(tester), [PandaPose.sad]);

    c.celebrate();
    await settle(tester);
    expect(shownPoses(tester), [PandaPose.excited]);

    c.greet();
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(shownPoses(tester), [PandaPose.sad]);
    expect(tester.takeException(), isNull);
  });

  test('cheer and wake clips are animated WebPs of a few seconds', () {
    for (final asset in [pandaCheerAsset, pandaWakeAsset]) {
      final bytes = File(asset).readAsBytesSync();
      final d = webpAnimationDuration(bytes)!;
      expect(d, greaterThan(const Duration(seconds: 1)));
      expect(d, lessThan(const Duration(seconds: 6)));
      expect(webpAnimationDuration(bytes.sublist(0, 10)), isNull);
    }
  });

  testWidgets('a sleeping panda wakes up before the cheer, others cheer right away', (tester) async {
    final cheer = (await tester.runAsync(() => PandaClipData.load(pandaCheerAsset)))!;
    final wake = (await tester.runAsync(() => PandaClipData.load(pandaWakeAsset)))!;
    final c = PandaStageController();
    await tester.pumpWidget(host(c, cheerAsset: pandaCheerAsset, wakeAsset: pandaWakeAsset));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    List<PandaClipData> playing() => tester.widget<PandaClip>(find.byType(PandaClip)).clips;

    c.celebrate();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(playing(), [wake, cheer]);

    // Ticking off another item mid-celebration does not go back to sleep.
    c.celebrate();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(playing(), [cheer]);
    // Still standing on the last frame: another tick replays the cheer only.
    await tester.pump(cheer.duration + pandaCheerLinger - const Duration(milliseconds: 500));
    expect(c.isCelebrating, isTrue);
    expect(stageHeight(tester), closeTo(320, 0.5));
    final run = tester.widget(find.byType(PandaClip)).key;
    c.celebrate();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(playing(), [cheer]);
    expect(tester.widget(find.byType(PandaClip)).key, isNot(run));
    await tester.pump(cheer.duration + pandaCheerLinger + const Duration(seconds: 1));
    expect(c.isCelebrating, isFalse);

    // Asleep again: the stage stays tall for both clips.
    c.celebrate();
    await tester.pump();
    await tester.pump(wake.duration + cheer.duration + pandaCheerLinger - const Duration(milliseconds: 100));
    expect(playing(), [wake, cheer]);
    expect(stageHeight(tester), closeTo(320, 0.5));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(stageHeight(tester), 150);

    c.idlePose = PandaPose.sad;
    await tester.pump();
    c.celebrate();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(playing(), [cheer]);
    await tester.pump(cheer.duration + pandaCheerLinger + const Duration(seconds: 1));
    expect(c.isCelebrating, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('celebrating plays the cheer clip and stays tall while it runs', (tester) async {
    final clip = (await tester.runAsync(() => PandaClipData.load(pandaCheerAsset)))!;
    final c = PandaStageController();
    await tester.pumpWidget(host(c, cheerAsset: pandaCheerAsset));
    // The stage picks the loaded clip up outside the test's fake clock.
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(find.byType(PandaClip), findsNothing);

    c.celebrate();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(c.isCelebrating, isTrue);
    expect(stageHeight(tester), closeTo(320, 0.5));
    expect(find.byType(PandaClip), findsOneWidget);
    expect(shownPoses(tester), isEmpty);
    final first = tester.widget(find.byType(PandaClip)).key;

    // Ticking off another item plays the clip again from the start.
    c.celebrate();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.widget(find.byType(PandaClip)).key, isNot(first));

    await tester.pump(clip.duration + pandaCheerLinger - const Duration(milliseconds: 500));
    expect(stageHeight(tester), closeTo(320, 0.5));

    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(stageHeight(tester), 150);
    expect(c.isCelebrating, isFalse);
    expect(find.byType(PandaClip), findsNothing);
    expect(shownPoses(tester), [PandaPose.sleeping]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cheer clip decodes and holds its last frame', (tester) async {
    final clip = (await tester.runAsync(() => PandaClipData.load(pandaCheerAsset)))!;
    var failed = false;
    final wake = (await tester.runAsync(() => PandaClipData.load(pandaWakeAsset)))!;
    await tester.pumpWidget(Center(
      child: SizedBox.square(dimension: 300, child: PandaClip(clips: [wake, clip], onError: () => failed = true)),
    ));
    RawImage shown() => tester.widget<RawImage>(find.byType(RawImage));
    expect(shown().image, isNull);

    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
    await tester.pump();
    expect(failed, isFalse);
    expect(shown().image, isNotNull);
    expect(shown().image!.width, shown().image!.height);

    // Frames are decoded in real time, but the timer to the next one runs on
    // the test clock: let it fire, then give the decoder a moment.
    var frames = 1;
    var last = shown().image!.clone();
    Future<void> step() async {
      await tester.pump(const Duration(seconds: 10));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 4)));
      await tester.pump();
      if (!shown().image!.isCloneOf(last)) {
        frames++;
        last.dispose();
        last = shown().image!.clone();
      }
    }

    // Until nothing new has come for a while: both clips played through
    // (24 frames a second) and the last frame stays.
    var idle = 0;
    for (var i = 0; i < 1000 && idle < 25; i++) {
      final before = frames;
      await step();
      idle = frames == before ? idle + 1 : 0;
    }
    final total = (wake.duration + clip.duration).inMilliseconds * 24 ~/ 1000;
    expect(frames, inInclusiveRange(total - 1, total));
    last.dispose();
    expect(failed, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('each pose paints without exceptions', (tester) async {
    for (final pose in PandaPose.values) {
      for (final phase in [0.0, 0.33, 0.72]) {
        await tester.pumpWidget(Center(
          child: SizedBox.square(
            dimension: 120,
            child: CustomPaint(
              painter: PandaPainter(pose: pose, phase: phase, earTilt: const Offset(0.8, -0.5), blink: phase),
            ),
          ),
        ));
        expect(tester.takeException(), isNull);
      }
    }
  });
}
