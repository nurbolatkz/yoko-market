import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yokomarket/widgets/ui/app_illustration.dart';
import 'package:yokomarket/widgets/ui/empty_state.dart';

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

const _empty = EmptyState(
  illustration: Illustrations.emptyCart,
  icon: Icon(Icons.shopping_cart_outlined, key: Key('fallback-icon')),
  headline: 'Корзина пуста',
  body: 'Добавьте товары',
);

void main() {
  tearDown(() => Illustrations.debugAvailable = {});

  test('path is null until the file is in the build', () {
    Illustrations.debugAvailable = {};
    expect(Illustrations.path(Illustrations.emptyCart), isNull);
    Illustrations.debugAvailable = {'empty_cart.png'};
    expect(
      Illustrations.path(Illustrations.emptyCart),
      'assets/illustrations/empty_cart.png',
    );
    expect(Illustrations.occasion('baby'), 'occasion_baby.png');
  });

  testWidgets('empty state keeps its icon while the picture is missing', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(_empty));
    expect(find.byKey(const Key('fallback-icon')), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('empty state shows the picture once the file is there', (
    tester,
  ) async {
    Illustrations.debugAvailable = {Illustrations.emptyCart};
    await tester.pumpWidget(_wrap(_empty));
    final image = find.byKey(const Key('illustration-empty_cart.png'));
    expect(image, findsOneWidget);
    expect(tester.getSize(image), const Size(160, 160));
  });
}
