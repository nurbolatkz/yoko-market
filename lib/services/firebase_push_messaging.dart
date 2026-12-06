import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import '../config/app_config.dart';
import 'push_service.dart';

/// [PushMessaging] on Firebase Cloud Messaging. Firebase is set up from the
/// `--dart-define` keys in [AppConfig], so the repo carries no Firebase
/// config files.
class FirebasePushMessaging implements PushMessaging {
  FirebaseMessaging get _fm => FirebaseMessaging.instance;

  static FirebaseOptions get _options => FirebaseOptions(
    apiKey: AppConfig.firebaseApiKey,
    appId: Platform.isIOS
        ? AppConfig.firebaseIosAppId
        : AppConfig.firebaseAndroidAppId,
    messagingSenderId: AppConfig.firebaseSenderId,
    projectId: AppConfig.firebaseProjectId,
    iosBundleId: Platform.isIOS ? 'kz.yokosun.yokomarket' : null,
  );

  @override
  Future<void> init() async {
    if (Firebase.apps.isEmpty) await Firebase.initializeApp(options: _options);
    // The app shows its own banner while open.
    await _fm.setForegroundNotificationPresentationOptions(
      alert: false,
      badge: true,
      sound: false,
    );
  }

  static PushPermission _map(AuthorizationStatus s) => switch (s) {
    AuthorizationStatus.authorized ||
    AuthorizationStatus.provisional => PushPermission.granted,
    AuthorizationStatus.denied ||
    AuthorizationStatus.deniedPermanently => PushPermission.denied,
    AuthorizationStatus.notDetermined => PushPermission.notAsked,
  };

  @override
  Future<PushPermission> permission() async =>
      _map((await _fm.getNotificationSettings()).authorizationStatus);

  @override
  Future<PushPermission> requestPermission() async =>
      _map((await _fm.requestPermission()).authorizationStatus);

  // The classic FCM registration token: what FCM HTTP v1 `message.token`
  // and the server's `/mobile/push-token` expect. The newer register() /
  // onRegistered give a Firebase Installation ID for direct send, which the
  // backend does not use.
  @override
  Future<String?> token() =>
      // ignore: deprecated_member_use
      _fm.getToken();

  @override
  Future<void> deleteToken() =>
      // ignore: deprecated_member_use
      _fm.deleteToken();

  @override
  Stream<String> get onTokenRefresh =>
      // ignore: deprecated_member_use
      _fm.onTokenRefresh;

  static PushMessage _msg(RemoteMessage m) => PushMessage(
    title: m.notification?.title,
    body: m.notification?.body,
    data: m.data,
  );

  @override
  Stream<PushMessage> get onForeground => FirebaseMessaging.onMessage.map(_msg);

  @override
  Stream<PushMessage> get onOpened =>
      FirebaseMessaging.onMessageOpenedApp.map(_msg);

  @override
  Future<PushMessage?> initialMessage() async {
    final m = await _fm.getInitialMessage();
    return m == null ? null : _msg(m);
  }
}
