import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yokomarket/models/order.dart';
import 'package:yokomarket/providers/auth_provider.dart';
import 'package:yokomarket/providers/orders_provider.dart';
import 'package:yokomarket/screens/order_detail_screen.dart';
import 'package:yokomarket/screens/orders_screen.dart';
import 'package:yokomarket/services/orders_api.dart';
import 'package:yokomarket/services/preview_auth.dart';
import 'package:yokomarket/theme/app_theme.dart';

class _Orders extends OrdersApi {
  _Orders(this.orders, {this.fail = false});
  final List<OrderSummary> orders;
  final bool fail;

  @override
  Future<List<OrderSummary>> getOrders({required String token}) async {
    if (fail) throw Exception('offline');
    return orders;
  }
}

OrderSummary _order(
  String id,
  String status, {
  int promo = 0,
  int bonus = 0,
  String? code,
}) => OrderSummary(
  id: id,
  orderNumber: 'A-$id',
  status: status,
  totalAmount: 24016,
  items: const [
    OrderItem(
      name: 'L54 PR Подгузники детские "YokoSun" Premium (9-13 кг ) 1/4',
      qty: 2,
      unitPrice: 8008,
    ),
    OrderItem(
      name:
          'Таблетки для посудомоечной машины YokoSun, бесфосфатные, 100 шт. '
          '(6 шт./кор)',
      qty: 1,
      unitPrice: 10692,
    ),
  ],
  address: 'г. Алматы, пр. Абая, 10, кв. 25',
  createdAt: DateTime(2026, 11, 30, 14, 20),
  promoCodeUsed: code,
  promoDiscount: promo,
  bonusUsed: bonus,
);

final _all = [
  _order('1051', 'shipped', promo: 500, bonus: 2192, code: 'YO500'),
  _order('1042', 'delivered'),
  _order('1039', 'pending_payment'),
  _order('1027', 'cancelled'),
];

Future<void> _pump(
  WidgetTester tester, {
  Widget home = const OrdersScreen(),
  List<OrderSummary>? orders,
  bool fail = false,
  Size size = const Size(390, 844),
  double scale = 1,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = AuthProvider(authService: PreviewAuthService());
  await auth.init();
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: auth),
          ChangeNotifierProvider(
            create: (_) =>
                OrdersProvider(api: _Orders(orders ?? _all, fail: fail)),
          ),
        ],
        child: MaterialApp(theme: AppTheme.light, home: home),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('Мои заказы', () {
    testWidgets('cards: number, status, date, items preview, total; '
        '«Повторить» only for finished orders', (tester) async {
      await _pump(tester);
      expect(find.text('Мои заказы'), findsOneWidget);
      expect(find.text('Заказ № A-1051'), findsOneWidget);
      expect(find.text('В доставке'), findsOneWidget);
      expect(find.text('30 ноября 2026 · 14:20'), findsWidgets);
      expect(find.textContaining('и ещё 1'), findsWidgets);
      expect(find.text('3 товара'), findsWidgets);
      expect(find.text('24 016 ₸'), findsWidgets);

      expect(find.byKey(const Key('reorder-1051')), findsNothing);
      expect(find.byKey(const Key('reorder-1042')), findsOneWidget);
    });

    testWidgets('a card opens its order', (tester) async {
      await _pump(tester);
      await tester.tap(find.text('Заказ № A-1051'));
      await tester.pumpAndSettle();
      expect(find.byType(OrderDetailScreen), findsOneWidget);
    });

    testWidgets('empty state', (tester) async {
      await _pump(tester, orders: const []);
      expect(find.text('Первая покупка впереди'), findsOneWidget);
      expect(find.text('Открыть каталог'), findsOneWidget);
    });

    testWidgets('error state with retry', (tester) async {
      await _pump(tester, fail: true);
      expect(find.byKey(const Key('orders-error')), findsOneWidget);
      expect(find.text('Повторить'), findsOneWidget);
    });
  });

  group('Заказ', () {
    testWidgets('shipped: timeline from the status, payment breakdown, '
        'no reorder', (tester) async {
      await _pump(tester, home: OrderDetailScreen(order: _all[0]));
      expect(find.text('Заказ № A-1051'), findsOneWidget);
      expect(find.byKey(const Key('order-progress')), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Semantics &&
              w.properties.label == 'Этап: В доставке, 3 из 4',
        ),
        findsOneWidget,
      );
      expect(find.text('Промокод YO500'), findsOneWidget);
      expect(find.text('−500 ₸'), findsOneWidget);
      expect(find.text('Оплачено YoCoin'), findsOneWidget);
      expect(find.text('−2 192 ₸'), findsOneWidget);
      expect(find.text('26 708 ₸'), findsOneWidget); // items subtotal
      final total = find.descendant(
        of: find.byKey(const Key('order-total')),
        matching: find.text('24 016 ₸'),
      );
      expect(total, findsOneWidget);
      expect(find.byKey(const Key('order-reorder')), findsNothing);
    });

    testWidgets('delivered: reorder button', (tester) async {
      await _pump(tester, home: OrderDetailScreen(order: _all[1]));
      expect(find.byKey(const Key('order-reorder')), findsOneWidget);
    });

    testWidgets('cancelled: no timeline, reorder kept', (tester) async {
      await _pump(tester, home: OrderDetailScreen(order: _all[3]));
      expect(find.byKey(const Key('order-progress')), findsNothing);
      expect(find.text('Отменён'), findsOneWidget);
      expect(find.byKey(const Key('order-reorder')), findsOneWidget);
    });
  });

  for (final (w, scale, platform) in [
    for (final w in [320.0, 375.0, 390.0, 402.0, 430.0])
      for (final scale in [1.0, 2.0]) (w, scale, TargetPlatform.iOS),
    (360.0, 1.0, TargetPlatform.android),
    (390.0, 2.0, TargetPlatform.android),
  ]) {
    testWidgets('${platform.name} ${w.toInt()} pt ×$scale: list and detail '
        'without overflow', (tester) async {
      final size = Size(w, w < 340 ? 568 : 844);
      await _pump(tester, size: size, scale: scale);
      expect(tester.takeException(), isNull);
      await tester.drag(
        find.byKey(const Key('orders-list')),
        const Offset(0, -3000),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      for (final o in [_all[0], _all[3]]) {
        await _pump(
          tester,
          home: OrderDetailScreen(order: o),
          size: size,
          scale: scale,
        );
        expect(tester.takeException(), isNull);
        await tester.drag(
          find.byKey(const Key('order-detail-list')),
          const Offset(0, -3000),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    }, variant: TargetPlatformVariant.only(platform));
  }
}
