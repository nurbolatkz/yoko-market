import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yokomarket/models/product.dart';
import 'package:yokomarket/preview/preview_fixtures.dart';
import 'package:yokomarket/providers/address_provider.dart';
import 'package:yokomarket/providers/auth_provider.dart';
import 'package:yokomarket/providers/market_provider.dart';
import 'package:yokomarket/screens/checkout_screen.dart';
import 'package:yokomarket/services/checkout_api.dart';
import 'package:yokomarket/services/preview_auth.dart';
import 'package:yokomarket/theme/app_theme.dart';

/// A small /checkout backend: same rules as Django's calculate_order for
/// the parts the screen shows (promo YOKO10 = −10 %, bonus ≤ 50 %, free
/// delivery from 10 000 ₸). Records every request body.
class _FakeServer extends Interceptor {
  _FakeServer({this.ordersEnabled = true, this.methods});

  final bool ordersEnabled;
  final List<Map<String, dynamic>>? methods;
  final estimates = <Map<String, dynamic>>[];
  final orders = <Map<String, dynamic>>[];

  Map<String, dynamic> _calc(Map<String, dynamic> body) {
    final items = (body['items'] as List).cast<Map<String, dynamic>>();
    final subtotal = items.fold<int>(
      0,
      (s, i) => s + (i['price'] as int) * (i['qty'] as int),
    );
    final promo = body['promo_code'] as String?;
    var discount = 0;
    String? promoError;
    if (promo == 'YOKO10') {
      discount = subtotal ~/ 10;
    } else if (promo != null) {
      promoError = 'promo_not_found';
    }
    final bonus = [
      (body['bonus_used'] as int?) ?? 0,
      4200,
      subtotal ~/ 2,
    ].reduce((a, b) => a < b ? a : b);
    final total = subtotal - discount - bonus;
    final free = subtotal >= 10000;
    return {
      'items': [
        for (final i in items)
          {
            'product_id': i['product_id'],
            'name': i['name'],
            'server_price': i['price'],
            'qty': i['qty'],
            'line_total': (i['price'] as int) * (i['qty'] as int),
          },
      ],
      'subtotal': subtotal,
      'promo_discount': discount,
      'promo_error': promoError,
      'bonus_applied': bonus,
      'items_total': total,
      'delivery': {
        'status': free ? 'free' : 'paid',
        'fee': free ? 0 : 1500,
        'free_above': 10000,
        'shortfall': free ? 0 : 10000 - subtotal,
      },
      'order_total': free ? total : total + 1500,
    };
  }

  @override
  void onRequest(RequestOptions o, RequestInterceptorHandler h) {
    Response<dynamic> ok(dynamic data, [int status = 200]) =>
        Response(requestOptions: o, data: data, statusCode: status);
    switch (o.path) {
      case '/settings/delivery':
        h.resolve(
          ok({
            'orders_enabled': ordersEnabled,
            'payment_methods':
                methods ??
                [
                  {'code': 'kaspi', 'name': 'Kaspi Pay', 'url': 'https://x'},
                ],
          }),
        );
      case '/checkout/cities':
        h.resolve(
          ok([
            {'code': 'almaty', 'name': 'Алматы'},
          ]),
        );
      case '/checkout/estimate':
        final body = Map<String, dynamic>.from(o.data as Map);
        estimates.add(body);
        h.resolve(ok(_calc(body)));
      case '/checkout':
        final body = Map<String, dynamic>.from(o.data as Map);
        orders.add(body);
        h.resolve(
          ok({
            'order_number': 'YK-1001',
            'total': _calc(body)['order_total'],
            'notified': true,
          }, 201),
        );
      default:
        h.reject(DioException(requestOptions: o, message: 'unexpected'));
    }
  }
}

Product _product(String id, int price) => Product(
  id: id,
  title: 'Подгузники YOKOSUN $id',
  description: '',
  price: price.toDouble(),
  imageUrl: '',
  category: 'Подгузники',
  packageInfo: '',
  inStock: true,
  stockQuantity: 10,
);

late _FakeServer _server;

Future<void> _pump(
  WidgetTester tester, {
  int qty = 2,
  bool ordersEnabled = true,
  Size size = const Size(390, 844),
  double scale = 1,
  List<Map<String, dynamic>>? methods,
  Map<String, Object> prefs = const {},
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  _server = _FakeServer(ordersEnabled: ordersEnabled, methods: methods);
  final dio = Dio(BaseOptions(baseUrl: 'https://test.local/api/v1'))
    ..interceptors.add(_server);
  final market = MarketProvider(
    catalogDataSource: PreviewCatalogDataSource(),
    homeInfoLoader: previewHomeInfo,
  )..addToCartWithQty(_product('a', 3200), qty);
  final auth = AuthProvider(authService: PreviewAuthService());
  await auth.init();

  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: auth),
          ChangeNotifierProvider.value(value: market),
          ChangeNotifierProvider(create: (_) => AddressProvider()),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
        debugShowCheckedModeBanner: false,
          home: CheckoutScreen(api: CheckoutApi(dio: dio)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _enterAddress(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('checkout-address')));
  await tester.pumpAndSettle();
  await tester.tap(find.byType(DropdownButtonFormField<String>));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Алматы').last);
  await tester.pumpAndSettle();
  await tester.enterText(find.widgetWithText(TextField, 'Улица'), 'пр. Абая');
  await tester.enterText(find.widgetWithText(TextField, 'Дом'), '10');
  await tester.tap(find.byKey(const Key('address-save')));
  await tester.pumpAndSettle();
}

Future<void> _applyPromo(WidgetTester tester, String code) async {
  final field = find.byKey(const Key('promo-field'));
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.enterText(field, code);
  await tester.pump();
  await tester.tap(find.byKey(const Key('promo-apply')));
  await tester.pumpAndSettle();
}

Future<void> _tapVisible(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

String _total(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('checkout-total'))).data!;

bool _canOrder(WidgetTester tester) {
  final button = find.descendant(
    of: find.byKey(const Key('checkout-place-order')),
    matching: find.byType(InkWell),
  );
  return tester.widget<InkWell>(button).onTap != null;
}

void main() {
  setUpAll(() async {
    final loader = FontLoader('NunitoSans');
    for (final w in ['Regular', 'SemiBold', 'Bold', 'ExtraBold']) {
      loader.addFont(
        Future.value(
          ByteData.sublistView(
            File('assets/fonts/NunitoSans_$w.ttf').readAsBytesSync(),
          ),
        ),
      );
    }
    await loader.load();
  });

  testWidgets('sections, payment info, button waits for an address', (
    tester,
  ) async {
    await _pump(tester, qty: 4); // 12 800 ₸ — free delivery
    expect(find.text('Товары · 1'), findsOneWidget);
    expect(find.byKey(const Key('payment-kaspi')), findsOneWidget);
    expect(_total(tester), '12 800 ₸');
    expect(_canOrder(tester), isFalse);
    expect(find.text('Укажите адрес доставки'), findsOneWidget);

    await _enterAddress(tester);
    expect(find.textContaining('г. Алматы, пр. Абая, 10'), findsOneWidget);
    expect(_server.estimates.last['address'], 'г. Алматы, пр. Абая, 10');
    expect(_canOrder(tester), isTrue);
  });

  testWidgets('below the free threshold: fixed delivery fee, order allowed', (
    tester,
  ) async {
    await _pump(tester, qty: 2); // 6 400 ₸ + 1 500 ₸ delivery
    await _enterAddress(tester);
    expect(_canOrder(tester), isTrue);
    expect(find.byKey(const Key('checkout-blocker')), findsNothing);
    expect(_total(tester), '7 900 ₸');
    await tester.drag(
      find.byKey(const Key('checkout-list')),
      const Offset(0, -2000),
    );
    await tester.pumpAndSettle();
    expect(find.text('1 500 ₸'), findsOneWidget);
    expect(find.textContaining('3 600 ₸'), findsWidgets);
  });

  testWidgets(
    'promo code: rejected → message, accepted → discount, removable',
    (tester) async {
      await _pump(tester, qty: 4);

      await _applyPromo(tester, 'nope');
      expect(_server.estimates.last['promo_code'], 'NOPE');
      expect(find.byKey(const Key('promo-error')), findsOneWidget);
      expect(find.byKey(const Key('promo-applied')), findsNothing);

      await _applyPromo(tester, 'yoko10');
      expect(find.byKey(const Key('promo-applied')), findsOneWidget);
      expect(find.text('Скидка 1 280 ₸'), findsOneWidget);
      expect(find.byKey(const Key('summary-promo')), findsOneWidget);
      expect(_total(tester), '11 520 ₸');

      await _tapVisible(tester, const Key('promo-remove'));
      expect(_server.estimates.last.containsKey('promo_code'), isFalse);
      expect(_total(tester), '12 800 ₸');
    },
  );

  testWidgets('YoCoin switch: server decides how much is deducted', (
    tester,
  ) async {
    await _pump(tester, qty: 4);
    await _tapVisible(tester, const Key('checkout-bonus-switch'));
    expect(_server.estimates.last['bonus_used'], 4200);
    expect(find.text('Спишется 4 200 ₸'), findsOneWidget);
    expect(_total(tester), '8 600 ₸');
  });

  testWidgets('places the order with promo, bonus and confirmed total', (
    tester,
  ) async {
    await _pump(tester, qty: 4);
    await _enterAddress(tester);
    await _applyPromo(tester, 'YOKO10');

    await tester.tap(find.byKey(const Key('checkout-place-order')));
    await tester.pumpAndSettle();

    final order = _server.orders.single;
    expect(order['promo_code'], 'YOKO10');
    expect(order['confirmed_total'], 11520);
    expect(order['address'], 'г. Алматы, пр. Абая, 10');
    expect(order['idempotency_key'], isNotEmpty);
    expect(find.byType(CheckoutScreen), findsNothing);
  });

  group('payment method', () {
    final kaspiOff = {
      'code': 'kaspi',
      'name': 'Kaspi Pay',
      'url': 'https://pay.kaspi.kz/pay/x',
      'enabled': false,
    };
    const kaspiOn = {
      'code': 'kaspi',
      'name': 'Kaspi Pay',
      'url': 'https://pay.kaspi.kz/pay/x',
      'enabled': true,
    };
    const card = {
      'code': 'freedompay',
      'name': 'Банковская карта',
      'enabled': true,
    };

    bool selected(WidgetTester tester, String code) =>
        find
            .descendant(
              of: find.byKey(Key('payment-$code')),
              matching: find.byIcon(Icons.radio_button_checked_rounded),
            )
            .evaluate()
            .isNotEmpty;

    testWidgets('Kaspi off: hidden, card preselected', (
      tester,
    ) async {
      await _pump(tester, qty: 4, methods: [kaspiOff, card]);
      expect(selected(tester, 'freedompay'), isTrue);
      expect(find.byKey(const Key('payment-kaspi')), findsNothing);
      expect(find.text('Перейти к оплате'), findsOneWidget);

      await tester.drag(
        find.byKey(const Key('checkout-list')),
        const Offset(0, 2000),
      );
      await tester.pumpAndSettle();
      await _enterAddress(tester);
      await tester.tap(find.byKey(const Key('checkout-place-order')));
      await tester.pumpAndSettle();
      expect(_server.orders.single['payment_method'], 'freedompay');
    });

    testWidgets('both on: the last used one is preselected, switchable', (
      tester,
    ) async {
      await _pump(
        tester,
        qty: 4,
        methods: [kaspiOn, card],
        prefs: {'checkout_payment_method': 'kaspi'},
      );
      expect(selected(tester, 'kaspi'), isTrue);
      expect(find.text('Оформить заказ'), findsOneWidget);
      expect(find.textContaining('Kaspi Pay — оплатите'), findsOneWidget);

      await _tapVisible(tester, const Key('payment-freedompay'));
      expect(selected(tester, 'freedompay'), isTrue);
      expect(find.text('Перейти к оплате'), findsOneWidget);
    });

    testWidgets('all off: the manager agrees payment, order still possible', (
      tester,
    ) async {
      await _pump(tester, qty: 4, methods: [kaspiOff]);
      expect(find.textContaining('Онлайн-оплата сейчас недоступна'),
          findsOneWidget);
      await _enterAddress(tester);
      expect(_canOrder(tester), isTrue);
      await tester.tap(find.byKey(const Key('checkout-place-order')));
      await tester.pumpAndSettle();
      expect(_server.orders.single.containsKey('payment_method'), isFalse);
    });
  });

  testWidgets('orders closed → explains and offers support', (tester) async {
    await _pump(tester, ordersEnabled: false);
    expect(find.text('Приём заказов скоро откроется'), findsOneWidget);
    expect(find.byKey(const Key('checkout-place-order')), findsNothing);
    expect(_server.estimates, isEmpty);
  });

  testWidgets('no overflow at 360 dp × 1.5', (tester) async {
    await _pump(tester, qty: 4, size: const Size(360, 740), scale: 1.5);
    expect(tester.takeException(), isNull);
    await tester.drag(
      find.byKey(const Key('checkout-list')),
      const Offset(0, -2000),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
