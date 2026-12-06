import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yokomarket/widgets/ui/motion.dart';

Widget _app(Widget child, {bool reduce = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduce),
    child: Scaffold(body: Center(child: child)),
  ),
);

double _scaleOf(WidgetTester tester) =>
    tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale;

void main() {
  group('PressFeedback', () {
    testWidgets('shrinks under the finger, springs back on release', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        _app(
          PressFeedback(
            child: ElevatedButton(
              onPressed: () => taps++,
              child: const Text('Купить'),
            ),
          ),
        ),
      );
      final g = await tester.startGesture(
        tester.getCenter(find.text('Купить')),
      );
      await tester.pump();
      expect(_scaleOf(tester), 0.97);
      await g.up();
      await tester.pumpAndSettle();
      expect(_scaleOf(tester), 1);
      expect(taps, 1, reason: 'the child still gets its tap');
    });

    testWidgets('no scaling when disabled or with reduce motion', (
      tester,
    ) async {
      for (final (enabled, reduce) in const [(false, false), (true, true)]) {
        await tester.pumpWidget(
          _app(
            PressFeedback(
              enabled: enabled,
              child: const SizedBox(width: 100, height: 50),
            ),
            reduce: reduce,
          ),
        );
        final g = await tester.startGesture(
          tester.getCenter(find.byType(SizedBox).last),
        );
        await tester.pump();
        expect(_scaleOf(tester), 1);
        await g.up();
        await tester.pumpAndSettle();
      }
    });
  });

  group('FavoriteHeart', () {
    Future<void> toggle(WidgetTester tester, bool on, {bool reduce = false}) =>
        tester.pumpWidget(_app(FavoriteHeart(isFavorite: on), reduce: reduce));

    testWidgets('pops with sparks when turned on, not when turned off', (
      tester,
    ) async {
      await toggle(tester, false);
      await toggle(tester, true);
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
      final sparks = find.descendant(
        of: find.byType(FavoriteHeart),
        matching: find.byType(Opacity),
      );
      expect(sparks, findsNWidgets(6));
      await tester.pumpAndSettle();
      expect(sparks, findsNothing);

      await toggle(tester, false);
      await tester.pump(const Duration(milliseconds: 120));
      expect(sparks, findsNothing);
      expect(find.byIcon(Icons.favorite_border_rounded), findsOneWidget);
    });

    testWidgets('reduce motion: just the filled heart', (tester) async {
      await toggle(tester, false, reduce: true);
      await toggle(tester, true, reduce: true);
      await tester.pump(const Duration(milliseconds: 120));
      expect(
        find.descendant(
          of: find.byType(FavoriteHeart),
          matching: find.byType(Opacity),
        ),
        findsNothing,
      );
    });
  });

  group('CountUpText', () {
    String fmt(int v) => '$v ₸';

    testWidgets('counts from 0, then from the previous value', (tester) async {
      await tester.pumpWidget(_app(CountUpText(value: 1000, format: fmt)));
      expect(find.text('0 ₸'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 300));
      final mid = tester.widget<Text>(find.byType(Text)).data!;
      expect(mid, isNot('0 ₸'));
      expect(mid, isNot('1000 ₸'));
      await tester.pumpAndSettle();
      expect(find.text('1000 ₸'), findsOneWidget);
      // Screen readers hear the final value only.
      expect(find.bySemanticsLabel('1000 ₸'), findsOneWidget);

      await tester.pumpWidget(_app(CountUpText(value: 1500, format: fmt)));
      expect(find.text('1000 ₸'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('1500 ₸'), findsOneWidget);
    });

    testWidgets('reduce motion shows the value at once', (tester) async {
      await tester.pumpWidget(
        _app(CountUpText(value: 1250, format: fmt), reduce: true),
      );
      expect(find.text('1250 ₸'), findsOneWidget);
    });
  });

  group('StaggeredEntrance', () {
    testWidgets('items fade in one after another', (tester) async {
      await tester.pumpWidget(
        _app(
          StaggerScope(
            child: Column(
              children: [
                for (var i = 0; i < 3; i++)
                  StaggeredEntrance(index: i, child: Text('item $i')),
              ],
            ),
          ),
        ),
      );
      double opacity(int i) => tester
          .widget<FadeTransition>(
            find
                .ancestor(
                  of: find.text('item $i'),
                  matching: find.byType(FadeTransition),
                )
                .first,
          )
          .opacity
          .value;
      await tester.pump(const Duration(milliseconds: 100));
      expect(opacity(0), greaterThan(opacity(2)));
      await tester.pumpAndSettle();
      expect(opacity(0), 1);
      expect(opacity(2), 1);
    });

    testWidgets('items mounted after the opening window appear at once', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await tester.pumpWidget(
          _app(const StaggerScope(child: SizedBox.shrink())),
        );
        await Future<void>.delayed(const Duration(milliseconds: 650));
      });
      await tester.pumpWidget(
        _app(
          const StaggerScope(
            child: StaggeredEntrance(index: 0, child: Text('late')),
          ),
        ),
      );
      expect(
        find.descendant(
          of: find.byType(StaggeredEntrance),
          matching: find.byType(SlideTransition),
        ),
        findsNothing,
      );
    });
  });
}
