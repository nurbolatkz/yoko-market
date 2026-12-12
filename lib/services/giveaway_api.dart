import 'package:dio/dio.dart';

import '../config/app_config.dart';
import '../models/giveaway.dart';
import 'api_client.dart';

/// «Розыгрыши»: list, one giveaway with the customer's tickets, joining.
/// See API_CONTRACT.md (`/giveaways`) and
/// waiting-backend-endpoints/giveaways.md.
///
/// Implementation is picked by `--dart-define=MOCK_GIVEAWAYS` (default
/// `true` until the backend is ready).
abstract class GiveawayApi {
  factory GiveawayApi() =>
      AppConfig.mockGiveaways ? MockGiveawayApi.shared : HttpGiveawayApi();

  /// Active first, then finished (newest first). Guests get the list
  /// without tickets.
  Future<List<Giveaway>> list(String? token);

  Future<Giveaway> get(String? token, String id);

  /// «Участвовать» — returns the giveaway with the new ticket(s).
  Future<Giveaway> join(String token, String id);
}

class HttpGiveawayApi implements GiveawayApi {
  HttpGiveawayApi({Dio? dio}) : _dio = dio ?? ApiClient.create();

  final Dio _dio;

  Options? _auth(String? token) =>
      token == null ? null : ApiClient.bearer(token);

  @override
  Future<List<Giveaway>> list(String? token) async {
    final resp = await _dio.get<dynamic>('/giveaways', options: _auth(token));
    return (resp.data as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(Giveaway.fromJson)
        .toList();
  }

  @override
  Future<Giveaway> get(String? token, String id) async {
    final resp = await _dio.get<dynamic>(
      '/giveaways/$id',
      options: _auth(token),
    );
    return Giveaway.fromJson(resp.data as Map<String, dynamic>);
  }

  @override
  Future<Giveaway> join(String token, String id) async {
    final resp = await _dio.post<dynamic>(
      '/giveaways/$id/join',
      options: ApiClient.bearer(token),
    );
    return Giveaway.fromJson(resp.data as Map<String, dynamic>);
  }
}

/// Demo data for development and UI preview.
class MockGiveawayApi implements GiveawayApi {
  MockGiveawayApi({
    this.delay = const Duration(milliseconds: 400),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static final shared = MockGiveawayApi();

  final Duration delay;
  final DateTime Function() _clock;

  static const activeId = 'giveaway-december';
  static const finishedId = 'giveaway-november';

  final _joined = <String>{};
  static const _firstTicket = '004217';

  static const _rules = [
    'Нажмите «Участвовать» — получите первый билет',
    '+1 билет за каждые 10 000 ₸ в заказе',
    '+2 билета за отзыв о купленном товаре',
  ];

  Giveaway _active(String id, {required bool signedIn}) {
    final now = _clock();
    final joined = signedIn && _joined.contains(id);
    return Giveaway(
      id: id,
      title: 'Новогодний розыгрыш',
      subtitle:
          'Покупайте подарки к празднику — и выиграйте годовой '
          'запас подгузников',
      status: 'active',
      prize: 'Годовой запас подгузников',
      description:
          'Участвуют заказы с 1 по 15 декабря. Победителя выберем случайно '
          'среди всех билетов и покажем здесь же.',
      endsAt: now.add(const Duration(days: 9, hours: 4, minutes: 20)),
      drawAt: DateTime(
        now.year,
        now.month,
        now.day,
        12,
      ).add(const Duration(days: 10)),
      joinRequired: true,
      ticketPerAmount: 10000,
      joined: joined,
      tickets: joined ? const [_firstTicket] : const [],
      rules: _rules,
    );
  }

  Giveaway _finished({required bool signedIn}) {
    final now = _clock();
    return Giveaway(
      id: finishedId,
      title: 'Розыгрыш ко Дню матери',
      status: 'finished',
      prize: 'Коляска Joie Versatrax',
      endsAt: now.subtract(const Duration(days: 20)),
      drawAt: now.subtract(const Duration(days: 19)),
      joined: signedIn,
      tickets: signedIn ? const ['003105', '003388'] : const [],
      rules: _rules,
      winners: const [
        GiveawayWinner(
          name: 'Динара С., +7 707 ••• 12 90',
          ticket: '003512',
          prize: 'Коляска Joie Versatrax',
        ),
      ],
    );
  }

  @override
  Future<List<Giveaway>> list(String? token) async {
    await Future<void>.delayed(delay);
    final signedIn = token != null;
    return [
      _active(activeId, signedIn: signedIn),
      _finished(signedIn: signedIn),
    ];
  }

  @override
  Future<Giveaway> get(String? token, String id) async {
    await Future<void>.delayed(delay);
    final signedIn = token != null;
    if (id == finishedId) return _finished(signedIn: signedIn);
    // Any other id (e.g. a giveaway banner) shows the active demo.
    return _active(id, signedIn: signedIn);
  }

  @override
  Future<Giveaway> join(String token, String id) async {
    await Future<void>.delayed(delay);
    _joined.add(id);
    return _active(id, signedIn: true);
  }
}
