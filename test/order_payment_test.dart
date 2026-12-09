import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yokomarket/models/checkout_estimate.dart';
import 'package:yokomarket/models/order.dart';
import 'package:yokomarket/providers/auth_provider.dart';
import 'package:yokomarket/screens/order_confirmation_screen.dart';
import 'package:yokomarket/screens/order_detail_screen.dart';
import 'package:yokomarket/services/checkout_api.dart';
import 'package:yokomarket/services/preview_auth.dart';
import 'package:yokomarket/theme/app_theme.dart';

/// `/payment/init`, `/my-orders/{id}`, `/settings/delivery` as Django
/// answers them.
class _Server extends Interceptor {
  String status = 'pending_payment';
  int inits = 0;
  bool initFails = false;

  @override
  void onRequest(RequestOptions o, RequestInterceptorHandler h) {
    Response<dynamic> ok(dynamic data) =>
        Response(requestOptions: o, data: data, statusCode: 200);
    if (o.path == '/payment/init') {
      inits++;
      if (initFails) {
        h.reject(
          DioException(
            requestOptions: o,
            response: Response(
              requestOptions: o,
              statusCode: 502,
              data: {'detail': 'gateway'},
            ),
          ),
        );
        return;
      }
      h.resolve(
        ok({'payment_url': 'https://bank.test/pay/1', 'payment_id': 'p1'}),
      );
    } else if (o.path.startsWith('/my-orders/')) {
      h.resolve(ok({'id': 'o1', 'status': status}));
    } else if (o.path == '/settings/delivery') {
      h.resolve(ok({'orders_enabled': true, 'payment_methods': _methods}));
    } else {
      h.reject(DioException(requestOptions: o, message: 'unexpected'));
    }
  }
}

const _methods = [
  {
    'code': 'kaspi',
    'name': 'Kaspi Pay',
    'url': 'https://pay.kaspi.kz/pay/shop',
    'enabled': true,
  },
  {
    'code': 'freedompay',
    'name': 'Банковская карта',
    'enabled': true,
    'test_card': {
      'number': '4111 1111 1111 1111',
      'expiry': '01/26',
      'cvv': '123',
      'name': 'TEST TEST',
    },
  },
];

final _parsed = CheckoutSettings.fromJson({
  'orders_enabled': true,
  'payment_methods': _methods,
}).paymentMethods;

late _Server _server;
late List<Uri> _opened;

Future<void> _pump(WidgetTester tester, Widget home) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = AuthProvider(authService: PreviewAuthService());
  await auth.init();
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: auth,
      child: MaterialApp(theme: AppTheme.light, home: home),
    ),
  );
  await tester.pumpAndSettle();
}

CheckoutApi _api() {
  final dio = Dio(BaseOptions(baseUrl: 'https://test.local/api/v1'))
    ..interceptors.add(_server);
  return CheckoutApi(dio: dio);
}

Widget _confirmation(String method) => OrderConfirmationScreen(
  result: const PlaceOrderResult(
    id: 'o1',
    orderNumber: 'YK-0042',
    total: 12800,
    notified: false,
    status: 'pending_payment',
  ),
  expectedTotal: 12800,
  paymentMethods: _parsed,
  paymentMethod: method,
  api: _api(),
  openUrl: (u) async {
    _opened.add(u);
    return true;
  },
);

void main() {
  setUp(() {
    _server = _Server();
    _opened = [];
  });

  test('settings: enabled and url are read', () {
    final off = PaymentMethod.fromJson({
      'code': 'kaspi',
      'name': 'Kaspi Pay',
      'url': 'https://pay.kaspi.kz/pay/x',
      'enabled': false,
    });
    expect(off.enabled, isFalse);
    expect(off.url, 'https://pay.kaspi.kz/pay/x');
    final old = PaymentMethod.fromJson({'code': 'freedompay', 'name': 'Карта'});
    expect(old.enabled, isTrue);
    expect(old.url, isNull);
    expect(old.isCard, isTrue);
  });

  testWidgets('card: bank page opens by itself, then paid', (tester) async {
    await _pump(tester, _confirmation('freedompay'));
    expect(_server.inits, 1);
    expect(_opened.single.toString(), 'https://bank.test/pay/1');
    expect(find.byKey(const Key('pay-waiting')), findsOneWidget);
    expect(find.text('Заказ создан — осталось оплатить'), findsOneWidget);
    expect(find.textContaining('Тестовая карта'), findsNothing);
    expect(find.byKey(const Key('confirm-done')), findsNothing);

    // Not paid yet: stays waiting.
    await tester.tap(find.byKey(const Key('pay-check')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pay-waiting')), findsOneWidget);

    _server.status = 'payment_received';
    await tester.tap(find.byKey(const Key('pay-check')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pay-paid')), findsOneWidget);
    expect(find.text('Заказ оплачен'), findsOneWidget);
    expect(find.text('Оплачено'), findsOneWidget);
    expect(find.text('Вернуться в магазин'), findsOneWidget);
  });

  testWidgets('card: bank error → message, switch to Kaspi', (tester) async {
    _server.initFails = true;
    await _pump(tester, _confirmation('freedompay'));
    expect(find.byKey(const Key('pay-error')), findsOneWidget);
    expect(_opened, isEmpty);

    await tester.tap(find.byKey(const Key('pay-switch-kaspi')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pay-error')), findsNothing);
    await tester.tap(find.byKey(const Key('pay-kaspi')));
    await tester.pumpAndSettle();
    expect(_opened.single.host, 'pay.kaspi.kz');
    expect(find.byKey(const Key('pay-waiting')), findsOneWidget);
  });

  testWidgets('Kaspi: nothing opens until the customer taps', (tester) async {
    await _pump(tester, _confirmation('kaspi'));
    expect(_opened, isEmpty);
    expect(find.text('Оплатить 12 800 ₸ в Kaspi'), findsOneWidget);
    expect(find.byKey(const Key('pay-copy-amount')), findsOneWidget);
    expect(find.text('Оплачу позже'), findsNothing);
    expect(find.byKey(const Key('confirm-view-orders')), findsOneWidget);
  });

  testWidgets('card: unpaid order was cancelled meanwhile', (tester) async {
    await _pump(tester, _confirmation('freedompay'));
    _server.status = 'cancelled';
    await tester.tap(find.byKey(const Key('pay-check')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pay-cancelled')), findsOneWidget);
    expect(find.text('Заказ отменён'), findsOneWidget);
  });

  testWidgets('order awaiting payment: «Оплатить» opens the methods', (
    tester,
  ) async {
    final order = OrderSummary(
      id: 'o1',
      orderNumber: 'YK-0042',
      status: 'pending_payment',
      totalAmount: 12800,
      items: const [OrderItem(name: 'Подгузники', qty: 2, unitPrice: 6400)],
      address: 'г. Алматы, пр. Абая, 10',
      createdAt: DateTime(2026, 12, 8),
      promoDiscount: 0,
      bonusUsed: 0,
    );
    await _pump(tester, OrderDetailScreen(order: order, api: _api()));
    expect(find.text('Оплатить 12 800 ₸'), findsOneWidget);
    await tester.tap(find.byKey(const Key('order-pay')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('order-pay-panel')), findsOneWidget);
    expect(find.byKey(const Key('pay-switch-freedompay')), findsOneWidget);
    expect(_opened, isEmpty, reason: 'no auto-open from the order screen');
  });
}
