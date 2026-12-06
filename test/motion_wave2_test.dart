import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yokomarket/widgets/orders/order_widgets.dart';
import 'package:yokomarket/widgets/ui/cart_flight.dart';
import 'package:yokomarket/widgets/ui/celebration.dart';
import 'package:yokomarket/widgets/ui/motion.dart';

Widget _app(Widget child, {bool reduce = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduce),
    child: Scaffold(body: child),
  ),
);

void main() {
  group('RollingNumber', () {
    Widget n(int v, {bool reduce = false}) => _app(
      Center(
        child: RollingNumber(
          value: v,
          textKey: const Key('qty'),
          style: const TextStyle(fontSize: 16),
        ),
      ),
      reduce: reduce,
    );

    testWidgets('rolls to the new value; one keyed number at any time', (
      tester,
    ) async {
      await tester.pumpWidget(n(1));
      await tester.pumpWidget(n(2));
      await tester.pump(const Duration(milliseconds: 80));
      // Mid-roll both numbers are drawn, but only the new one is keyed.
      expect(find.text('1'), findsOneWidget);
      expect(find.byKey(const Key('qty')), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(const Key('qty'))).data, '2');
      await tester.pumpAndSettle();
      expect(find.text('1'), findsNothing);
      expect(find.text('2'), findsOneWidget);
    });

    testWidgets('reduce motion: plain swap', (tester) async {
      await tester.pumpWidget(n(3, reduce: true));
      await tester.pumpWidget(n(2, reduce: true));
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.text('3'), findsNothing);
      expect(find.text('2'), findsOneWidget);
    });
  });

  group('CartFlight', () {
    Widget shop({bool reduce = false, int count = 0}) => _app(
      Column(
        children: [
          Builder(
            builder: (context) => TextButton(
              key: const Key('add'),
              onPressed: () => CartFlight.launch(context, imageUrl: ''),
              child: const Text('В корзину'),
            ),
          ),
          const Spacer(),
          CartBadgeBounce(
            count: count,
            child: Icon(Icons.shopping_cart, key: CartFlight.target),
          ),
        ],
      ),
      reduce: reduce,
    );

    testWidgets('photo arcs to the cart icon, then the badge bounces', (
      tester,
    ) async {
      await tester.pumpWidget(shop());
      final landed = CartFlight.landed.value;
      await tester.tap(find.byKey(const Key('add')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(CartFlight.inFlight, isTrue);
      final mid = tester.getCenter(
        find
            .descendant(
              of: find.byType(Overlay).first,
              matching: find.byType(DecoratedBox),
            )
            .last,
      );
      final from = tester.getCenter(find.byKey(const Key('add')));
      final to = tester.getCenter(find.byKey(CartFlight.target));
      expect(mid.dy, greaterThan(from.dy - 130));
      expect(mid.dy, lessThan(to.dy));

      // The count grows at once, but the badge waits for the landing.
      await tester.pumpWidget(shop(count: 1));
      final scale = find.descendant(
        of: find.byType(CartBadgeBounce),
        matching: find.byType(ScaleTransition),
      );
      expect(tester.widget<ScaleTransition>(scale).scale.value, 1);

      await tester.pump(CartFlight.duration);
      await tester.pump(const Duration(milliseconds: 100));
      expect(CartFlight.inFlight, isFalse);
      expect(CartFlight.landed.value, landed + 1);
      await tester.pump(const Duration(milliseconds: 60));
      expect(tester.widget<ScaleTransition>(scale).scale.value, greaterThan(1));
      await tester.pumpAndSettle();
    });

    testWidgets('no flight with reduce motion or without a visible cart', (
      tester,
    ) async {
      await tester.pumpWidget(shop(reduce: true));
      await tester.tap(find.byKey(const Key('add')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(CartFlight.inFlight, isFalse);

      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => TextButton(
              key: const Key('add'),
              onPressed: () => CartFlight.launch(context, imageUrl: ''),
              child: const Text('В корзину'),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('add')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(CartFlight.inFlight, isFalse);
    });
  });

  group('Order placed', () {
    testWidgets('check draws, confetti falls once and clears', (tester) async {
      await tester.pumpWidget(
        _app(const ConfettiBurst(child: Center(child: SuccessCheck()))),
      );
      final confetti = find.descendant(
        of: find.byType(ConfettiBurst),
        matching: find.byType(CustomPaint),
      );
      final before = confetti.evaluate().length;
      await tester.pump(const Duration(milliseconds: 800));
      expect(confetti.evaluate().length, greaterThan(before));
      await tester.pumpAndSettle();
      expect(confetti.evaluate().length, before);
      expect(find.bySemanticsLabel('Готово'), findsOneWidget);
    });

    testWidgets('reduce motion: no confetti', (tester) async {
      await tester.pumpWidget(
        _app(
          const ConfettiBurst(child: Center(child: SuccessCheck())),
          reduce: true,
        ),
      );
      await tester.pump(const Duration(milliseconds: 800));
      expect(
        find.descendant(
          of: find.byType(ConfettiBurst),
          matching: find.byType(IgnorePointer),
        ),
        findsNothing,
      );
    });
  });

  group('OrderProgress', () {
    Color dot(WidgetTester tester, int i) {
      final c = tester.widget<Container>(find.byKey(ValueKey('order-dot-$i')));
      return ((c.decoration as BoxDecoration?)?.color)!;
    }

    testWidgets('line draws to the reached step, dots light in turn', (
      tester,
    ) async {
      await tester.pumpWidget(_app(const OrderProgress(status: 'shipped')));
      await tester.pump(const Duration(milliseconds: 50));
      final first = dot(tester, 0);
      final third = dot(tester, 2);
      expect(first, isNot(third), reason: 'step 3 not reached yet');
      await tester.pumpAndSettle();
      expect(dot(tester, 2), first);
      expect(dot(tester, 3), isNot(first), reason: 'delivered not reached');
      expect(find.bySemanticsLabel('Этап: В доставке, 3 из 4'), findsOneWidget);
    });

    testWidgets('reduce motion: drawn at once', (tester) async {
      await tester.pumpWidget(
        _app(const OrderProgress(status: 'shipped'), reduce: true),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(dot(tester, 2), dot(tester, 0));
    });
  });
}
