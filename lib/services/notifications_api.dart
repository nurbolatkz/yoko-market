import 'package:dio/dio.dart';

import '../config/app_config.dart';
import '../models/app_notification.dart';
import 'api_client.dart';

/// «Уведомления»: order statuses, cashback, gift cards, promos.
///
/// The backend has no notification feed yet (only `POST /mobile/push-token`,
/// which stores tokens but sends nothing) — see
/// waiting-backend-endpoints/notifications.md. Until it exists the app uses
/// [MockNotificationsApi]: `--dart-define=MOCK_NOTIFICATIONS=false` switches
/// to the real endpoints.
abstract class NotificationsApi {
  factory NotificationsApi() => AppConfig.mockNotifications
      ? MockNotificationsApi()
      : HttpNotificationsApi();

  Future<NotificationsPage> list(String token, {String? cursor});

  Future<void> markRead(String token, List<String> ids);

  Future<void> markAllRead(String token);
}

class HttpNotificationsApi implements NotificationsApi {
  HttpNotificationsApi({Dio? dio}) : _dio = dio ?? ApiClient.create();

  final Dio _dio;

  @override
  Future<NotificationsPage> list(String token, {String? cursor}) async {
    final resp = await _dio.get<dynamic>(
      '/notifications',
      queryParameters: {'limit': 30, 'cursor': ?cursor},
      options: ApiClient.bearer(token),
    );
    return NotificationsPage.fromJson(resp.data as Map<String, dynamic>);
  }

  @override
  Future<void> markRead(String token, List<String> ids) async {
    await _dio.post<dynamic>(
      '/notifications/read',
      data: {'ids': ids},
      options: ApiClient.bearer(token),
    );
  }

  @override
  Future<void> markAllRead(String token) async {
    await _dio.post<dynamic>(
      '/notifications/read',
      data: {'all': true},
      options: ApiClient.bearer(token),
    );
  }
}

/// Realistic demo feed: one order going through its statuses, monthly
/// cashback, a gift card and a promo. 500 ms delay like the other mocks.
class MockNotificationsApi implements NotificationsApi {
  MockNotificationsApi({
    this.delay = const Duration(milliseconds: 500),
    this.now,
  });

  final Duration delay;

  /// Fixed «now» for tests.
  final DateTime? now;
  final Set<String> _read = {'n5', 'n6'};

  List<Map<String, dynamic>> _json() {
    final now = this.now ?? DateTime.now();
    String ago(Duration d) => now.subtract(d).toUtc().toIso8601String();
    Map<String, dynamic> order(String status) => {
      'id': 'demo-order-1042',
      'order_number': 'A-1042',
      'status': status,
    };
    return [
      {
        'id': 'n1',
        'type': 'order_status',
        'title': 'Заказ A-1042 доставлен',
        'body': 'Спасибо за покупку! Оцените товары — это займёт минуту.',
        'created_at': ago(const Duration(minutes: 12)),
        'order': order('delivered'),
      },
      {
        'id': 'n2',
        'type': 'order_status',
        'title': 'Заказ A-1042 в пути',
        'body': 'Курьер выехал. Доставим сегодня до 20:00.',
        'created_at': ago(const Duration(hours: 3)),
        'order': order('shipped'),
      },
      {
        'id': 'n3',
        'type': 'cashback',
        'title': 'Кэшбэк за октябрь начислен',
        'body': '+1 250 YoCoin уже на балансе. В ноябре вы на уровне 3 %.',
        'created_at': ago(const Duration(days: 1, hours: 2)),
      },
      {
        'id': 'n4',
        'type': 'order_status',
        'title': 'Заказ A-1042 подтверждён',
        'body': 'Менеджер подтвердил заказ и отправил ссылку на оплату.',
        'created_at': ago(const Duration(days: 1, hours: 5)),
        'order': order('confirmed'),
      },
      {
        'id': 'n5',
        'type': 'gift_card',
        'title': 'Подарочная карта активирована',
        'body': '10 000 ₸ на балансе кошелька. Действует до 30 мая.',
        'created_at': ago(const Duration(days: 4)),
      },
      {
        'id': 'n6',
        'type': 'promo',
        'title': 'Скидки до 30 % на подгузники',
        'body': 'Только до воскресенья — на всю линейку PREMIUM.',
        'created_at': ago(const Duration(days: 9)),
      },
    ];
  }

  @override
  Future<NotificationsPage> list(String token, {String? cursor}) async {
    await Future<void>.delayed(delay);
    final items = [
      for (final j in _json())
        AppNotification.fromJson({...j, 'is_read': _read.contains(j['id'])}),
    ];
    return NotificationsPage(
      items: items,
      unreadCount: items.where((n) => !n.isRead).length,
    );
  }

  @override
  Future<void> markRead(String token, List<String> ids) async {
    await Future<void>.delayed(delay ~/ 5);
    _read.addAll(ids);
  }

  @override
  Future<void> markAllRead(String token) async {
    await Future<void>.delayed(delay ~/ 5);
    _read.addAll(_json().map((j) => j['id'] as String));
  }
}
