import 'package:ashfold/features/annotation/input.dart';
import 'package:ashfold/features/annotation/mark.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'pen owns stroke and rejects palm, touch still pans and pinches afterwards',
    (tester) async {
      final tools = <Tool>[];
      var moves = 0, ends = 0, scales = 0;
      var maxPointers = 0;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onScaleUpdate: (d) {
                  scales++;
                  if (d.pointerCount > maxPointers) {
                    maxPointers = d.pointerCount;
                  }
                },
              ),
              ToolInput(
                tool: Tool.ink,
                start: (t, p) => tools.add(t),
                move: (_) => moves++,
                end: (_) => ends++,
                cancel: () => fail('unexpected cancel'),
                touch: () => scales = 0,
              ),
            ],
          ),
        ),
      );
      final pen = await tester.startGesture(
        const Offset(80, 120),
        kind: PointerDeviceKind.stylus,
      );
      await pen.moveBy(const Offset(80, 30));
      final palm = await tester.startGesture(const Offset(300, 220));
      await palm.moveBy(const Offset(0, -80));
      await palm.moveBy(const Offset(0, -40));
      await palm.up();
      await pen.up();
      expect(scales, 0);
      expect(moves, greaterThan(0));
      expect(ends, 1);
      expect(tools, [Tool.ink]);
      final one = await tester.startGesture(const Offset(120, 200));
      await one.moveBy(const Offset(0, 70));
      await one.moveBy(const Offset(0, 60));
      expect(scales, greaterThan(0));
      final two = await tester.startGesture(const Offset(290, 100));
      await two.moveBy(const Offset(120, 0));
      await two.moveBy(const Offset(110, 0));
      await two.up();
      await one.up();
      expect(maxPointers, 2);
      expect(tools, [Tool.ink]);
      final eraser = await tester.startGesture(
        const Offset(80, 120),
        kind: PointerDeviceKind.invertedStylus,
      );
      await eraser.up();
      expect(tools.last, Tool.erase);

      // Palm landing slightly before the stylus nib is cancelled cleanly.
      scales = 0;
      final earlyPalm = await tester.startGesture(const Offset(240, 240));
      await earlyPalm.moveBy(const Offset(0, -4));
      final secondPen = await tester.startGesture(
        const Offset(100, 140),
        kind: PointerDeviceKind.stylus,
      );
      await tester.pump();
      await earlyPalm.moveBy(const Offset(0, -90));
      await secondPen.moveBy(const Offset(50, 10));
      await earlyPalm.up();
      await secondPen.up();
      expect(scales, 0);
      expect(ends, 3);
    },
  );

  testWidgets('inverted stylus erases even while in read mode', (tester) async {
    final tools = <Tool>[];
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: ToolInput(
          tool: Tool.read,
          start: (t, _) => tools.add(t),
          move: (_) {},
          end: (_) {},
          cancel: () {},
          touch: () {},
        ),
      ),
    );
    final pen = await tester.startGesture(
      const Offset(40, 40),
      kind: PointerDeviceKind.stylus,
    );
    await pen.up();
    expect(tools, isEmpty);
    final tail = await tester.startGesture(
      const Offset(40, 40),
      kind: PointerDeviceKind.invertedStylus,
    );
    await tail.up();
    expect(tools, [Tool.erase]);
  });
}
