import 'package:flutter/foundation.dart';

import '../models/app_notification.dart';
import '../services/notifications_api.dart';

/// Notification feed + unread count, shared by Profile (badge) and the
/// «Уведомления» screen. Marking read is optimistic: the list updates at
/// once and is restored if the server call fails.
class NotificationsProvider with ChangeNotifier {
  NotificationsProvider({NotificationsApi? api})
    : _api = api ?? NotificationsApi();

  final NotificationsApi _api;

  List<AppNotification> _items = const [];
  int _unread = 0;
  bool _loading = false;
  bool _loaded = false;
  String? _error;

  List<AppNotification> get items => _items;
  int get unreadCount => _unread;
  bool get loading => _loading;
  bool get loaded => _loaded;
  String? get error => _error;

  Future<void> load(String token) async {
    if (_loading) return;
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final page = await _api.list(token);
      _items = page.items;
      _unread = page.unreadCount;
      _loaded = true;
    } catch (_) {
      _error = 'Не удалось загрузить уведомления';
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> markRead(String token, AppNotification n) async {
    if (n.isRead) return;
    final before = _items;
    _set([for (final x in _items) x.id == n.id ? x.copyWith(isRead: true) : x]);
    try {
      await _api.markRead(token, [n.id]);
    } catch (_) {
      _set(before);
    }
  }

  Future<void> markAllRead(String token) async {
    if (_unread == 0) return;
    final before = _items;
    _set([for (final x in _items) x.copyWith(isRead: true)]);
    try {
      await _api.markAllRead(token);
    } catch (_) {
      _set(before);
    }
  }

  /// On logout.
  void clear() {
    _items = const [];
    _unread = 0;
    _loaded = false;
    _error = null;
    notifyListeners();
  }

  void _set(List<AppNotification> items) {
    _items = items;
    _unread = items.where((n) => !n.isRead).length;
    notifyListeners();
  }
}
