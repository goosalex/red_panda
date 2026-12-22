import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:red_panda/ui/panda/panda_stage.dart';

/// The celebration frames in assets/panda/ (excited_N.png): played once per
/// celebration, then the stage goes back to rest.
void main() {
  Widget host(PandaStageController c, {bool reduceMotion = false}) => MediaQuery(
        data: MediaQueryData(disableAnimations: reduceMotion),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Column(children: [
            PandaStage(key: const Key('stage'), controller: c),
            const Expanded(child: SizedBox()),
          ]),
        ),
      );

  /// Index of the excited frame on screen, or null when another pose shows.
  int? frame(WidgetTester t) {
    for (final w in t.widgetList<Image>(find.byType(Image))) {
      final p = w.image;
      if (p is AssetImage) {
        final m = RegExp(r'assets/panda/excited_(\d+)\.png$').firstMatch(p.assetName);
        if (m != null) return int.parse(m.group(1)!);
      }
    }
    return null;
  }

  Future<void> loadArt(WidgetTester t, Widget w) async {
    await t.runAsync(() async {
      await t.pumpWidget(w);
      await Future<void>.delayed(const Duration(milliseconds: 800));
    });
    await t.pump();
  }

  // Small steps: tickers only move on frames.
  Future<void> run(WidgetTester t, int ms) async {
    for (var i = 0; i < ms ~/ 50; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('the cheer clip plays once, front to back, then the panda rests', (tester) async {
    final c = PandaStageController();
    await loadArt(tester, host(c));
    expect(frame(tester), isNull);

    c.celebrate();
    await tester.pump();
    await run(tester, 600); // sat up, clip running
    final early = frame(tester);
    expect(early, isNotNull, reason: 'excited frames are bundled and shown');
    expect(early, greaterThan(0));

    await run(tester, 500);
    final later = frame(tester)!;
    expect(later, greaterThan(early!));
    expect(c.isCelebrating, isTrue);

    // Near the end of the hold he is still up, on the clip's last frame.
    await run(tester, 1000);
    final last = frame(tester)!;
    expect(last, greaterThan(later));
    await run(tester, 100);
    expect(frame(tester), last, reason: 'holds the last frame, no loop');

    await run(tester, 2500);
    expect(c.isCelebrating, isFalse);
    expect(tester.getSize(find.byKey(const Key('stage'))).height, 150);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Reduce Motion shows the first frame as a still', (tester) async {
    final c = PandaStageController();
    await loadArt(tester, host(c, reduceMotion: true));
    c.celebrate();
    await tester.pump();
    await run(tester, 700);
    expect(frame(tester), 0);
    await tester.pump(const Duration(seconds: 2));
    expect(c.isCelebrating, isFalse);
  });
}
