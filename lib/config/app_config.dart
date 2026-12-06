import 'package:flutter/foundation.dart' show kDebugMode;

abstract final class AppConfig {
  static const uiPreview = bool.fromEnvironment('UI_PREVIEW');
  static const mockAccountRecovery = bool.fromEnvironment('MOCK_RECOVERY', defaultValue: true);

  /// Loyalty rules (monthly cashback model from Figma, AGENTS.md §9).
  /// Mock until the backend ships the new rules: --dart-define=MOCK_LOYALTY=false
  static const mockLoyalty = bool.fromEnvironment('MOCK_LOYALTY', defaultValue: true);

  /// Wallet + gift cards (`/wallet`, `/gift-cards/*`, see API_CONTRACT.md).
  /// Mock until the backend is ready: --dart-define=MOCK_WALLET=false
  static const mockWallet = bool.fromEnvironment('MOCK_WALLET', defaultValue: true);

  /// Login code via WhatsApp first, SMS as the reserve
  /// (waiting-backend-endpoints/whatsapp-otp.md). Off until the server has
  /// the WhatsApp gateway: --dart-define=OTP_WHATSAPP=true
  static const otpWhatsapp = bool.fromEnvironment('OTP_WHATSAPP');

  /// Phone + password sign-in (waiting-backend-endpoints/password-auth.md):
  /// --dart-define=PASSWORD_AUTH=true. Off by default — the code-only flow
  /// stays until the backend ships the endpoints. On in UI_PREVIEW builds.
  static const passwordAuth = bool.fromEnvironment('PASSWORD_AUTH');
  static bool get passwordAuthEnabled => passwordAuth || uiPreview;

  /// Mock until the backend is ready: --dart-define=MOCK_PASSWORD_AUTH=false
  static const mockPasswordAuth = bool.fromEnvironment(
    'MOCK_PASSWORD_AUTH',
    defaultValue: true,
  );

  /// «Уведомления» feed (`/notifications`, waiting-backend-endpoints/
  /// notifications.md). Mock until the backend is ready:
  /// --dart-define=MOCK_NOTIFICATIONS=false
  static const mockNotifications =
      bool.fromEnvironment('MOCK_NOTIFICATIONS', defaultValue: true);

  /// «Розыгрыши» (`/giveaways`, waiting-backend-endpoints/giveaways.md).
  /// Mock until the backend is ready: --dart-define=MOCK_GIVEAWAYS=false
  static const mockGiveaways =
      bool.fromEnvironment('MOCK_GIVEAWAYS', defaultValue: true);

  /// Tickets, joining and the Profile «Розыгрыши» list. Hidden in release
  /// builds while mocked — a giveaway banner then opens the plain promotion
  /// page, as before.
  static bool get giveawaysVisible =>
      !mockGiveaways || kDebugMode || uiPreview;

  /// «Мой кошелёк» entry point. Hidden in release builds while the wallet is
  /// mocked, so real users never see demo balances; visible in debug /
  /// UI-preview builds and as soon as `MOCK_WALLET=false`.
  static bool get walletVisible => !mockWallet || kDebugMode || uiPreview;

  /// Push notifications (Firebase Cloud Messaging). Off until the Firebase
  /// project's keys are passed at build time — no google-services.json or
  /// GoogleService-Info.plist in the repo:
  ///   --dart-define=FIREBASE_API_KEY=… --dart-define=FIREBASE_PROJECT_ID=…
  ///   --dart-define=FIREBASE_SENDER_ID=…
  ///   --dart-define=FIREBASE_ANDROID_APP_ID=… --dart-define=FIREBASE_IOS_APP_ID=…
  static const firebaseApiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const firebaseProjectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const firebaseSenderId = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const firebaseAndroidAppId =
      String.fromEnvironment('FIREBASE_ANDROID_APP_ID');
  static const firebaseIosAppId = String.fromEnvironment('FIREBASE_IOS_APP_ID');

  /// True when the Firebase keys for push are in the build.
  static bool get pushConfigured =>
      firebaseApiKey.isNotEmpty &&
      firebaseProjectId.isNotEmpty &&
      firebaseSenderId.isNotEmpty &&
      (firebaseAndroidAppId.isNotEmpty || firebaseIosAppId.isNotEmpty);

  /// Enable fast login UI (PIN + biometrics).
  /// Enabled by default. To disable for a hotfix build, pass:
  ///   --dart-define=FAST_LOGIN_ENABLED=false
  static const fastLoginEnabled = bool.fromEnvironment(
    'FAST_LOGIN_ENABLED',
    defaultValue: true,
  );

  // Override at build time with --dart-define=API_BASE=<url>
  // Android emulator → local backend:  --dart-define=API_BASE=http://10.0.2.2:8010/api/v1
  // iOS Simulator   → local backend:  --dart-define=API_BASE=http://127.0.0.1:8010/api/v1
  // Real device on LAN:               --dart-define=API_BASE=http://<LAN_IP>:8010/api/v1
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE',
    // Mobile API domain (since 2026-12 the backend is split:
    // app.yoko-sun.kz — mobile app, dashboard.yoko-sun.kz — manager dashboard).
    defaultValue: 'https://app.yoko-sun.kz/api/v1',
  );

  static String get apiOrigin =>
      apiBaseUrl.replaceFirst(RegExp(r'/api/v1/?$'), '');

  // The public-facing domain used in referral invite links and deep links.
  // app.yoko-sun.kz serves the mobile API and the invite / deep links
  // (Android App Links, iOS Universal Links, AASA); dashboard.yoko-sun.kz is
  // the manager dashboard only.
  static const inviteDomain = String.fromEnvironment(
    'INVITE_DOMAIN',
    defaultValue: 'https://app.yoko-sun.kz',
  );
}
