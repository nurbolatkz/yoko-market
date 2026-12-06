# YO market

YO market (YokoMarket) is a Flutter shopping app for baby-care and household
products in Kazakhstan, for iOS and Android. The interface is Russian, in the
YO market style: warm peach pages, white cards, brand orange→red actions and
the client's logo (`YoMarketLogo`). Design rules live in
`.claude/skills/yoko-mobile-design` and `AGENTS.md`.

## Features

- **Storefront** — Home with banners, categories, «Полезное» tiles (bonuses,
  delivery, gift certificate, giveaway), one «Товары» shelf with chips,
  recently viewed; catalog with search, filters and sorting; product pages.
- **Cart and checkout** — delivery address, cities, YoCoin and gift balance,
  order confirmation; orders with a status timeline, reorder.
- **Account** — sign-in by phone code (password sign-in behind
  `PASSWORD_AUTH`), PIN / Face ID, profile, addresses, notifications and
  push,
  invite friends (`/invite/<code>`).
- **Wallet** — «Мой кошелёк»: gift balance, YoCoin, monthly cashback level,
  history.
- **Gift certificate** — balance and «Вы подарили»; a three-step wizard to
  gift one (design and amount → recipient, greeting, send time → review and
  Kaspi payment); activation by code or by the link `/gift/<code>`, where the
  card flips to the giver's design.
- **Giveaways** — «Розыгрыш»: prize, split-flap countdown, «Ваши билеты»
  with «Участвовать», winners; Profile › «Розыгрыши»; link `/promo/<id>`.
- **Motion** — press feedback, photo Hero, favourite pop, count-up numbers,
  fly-to-cart, order-placed check and confetti, certificate flip. Everything
  respects the system «reduce motion» setting.

## Technology

- Flutter and Dart, Material 3 with the YO market theme (`lib/theme`)
- Provider for application state, Dio for the REST API
- `app_links` for Universal Links / App Links

## Getting started

```bash
flutter pub get
flutter run
```

The API base URL defaults to `https://app.yoko-sun.kz/api/v1` (mobile API;
`dashboard.yoko-sun.kz` is the manager dashboard only). Point a build
elsewhere with:

```bash
flutter run --dart-define=API_BASE=http://10.0.2.2:8010/api/v1
```

Screens with demo data and no network calls:

```bash
flutter run --dart-define=UI_PREVIEW=true
```

### Features waiting for the backend

Until the Django backend ships an endpoint, the app uses a mock. The wallet,
gift certificates and giveaways stay hidden in release builds while mocked,
so real users never see demo balances or tickets. When the backend is ready, build with the flag set to `false` and check the
«Как проверить» section of the spec.

| Flag (default) | Feature | Spec |
|---|---|---|
| `MOCK_WALLET` (`true`) | Wallet, gift certificates | `waiting-backend-endpoints/gift-cards.md` |
| `MOCK_GIVEAWAYS` (`true`) | Giveaways and tickets | `waiting-backend-endpoints/giveaways.md` |
| `MOCK_LOYALTY` (`true`) | Monthly cashback rules | `waiting-backend-endpoints/loyalty-level.md` |
| `MOCK_NOTIFICATIONS` (`true`) | Notification feed | `waiting-backend-endpoints/notifications.md` |
| `PASSWORD_AUTH` (`false`), `MOCK_PASSWORD_AUTH` (`true`) | Password sign-in | `waiting-backend-endpoints/password-auth.md` |
| `OTP_WHATSAPP` (`false`) | Sign-in code via WhatsApp | `waiting-backend-endpoints/whatsapp-otp.md` |

For example:

```bash
flutter build ios --dart-define=MOCK_WALLET=false --dart-define=MOCK_GIVEAWAYS=false
```

The full backend task list, in priority order:
`waiting-backend-endpoints/TZ-launch-2026-12.md`. Endpoint contracts:
`API_CONTRACT.md`.

### Push notifications

Firebase Cloud Messaging, off unless the build has the Firebase keys:

```bash
flutter run --dart-define=FIREBASE_API_KEY=… --dart-define=FIREBASE_PROJECT_ID=… \
  --dart-define=FIREBASE_SENDER_ID=… --dart-define=FIREBASE_ANDROID_APP_ID=… \
  --dart-define=FIREBASE_IOS_APP_ID=…
```

The app asks for permission after the first order (and in Settings), sends
the token to `POST /mobile/push-token`, and opens the order, certificate,
giveaway or wallet when a push is tapped. Server side:
`waiting-backend-endpoints/push.md`.

### Deep links

`https://app.yoko-sun.kz/…` opens the app (Android App Links in
`AndroidManifest.xml`, iOS `applinks:app.yoko-sun.kz`):

| Path | Opens |
|---|---|
| `/invite/<code>` | Sign-up with the referral code filled in |
| `/gift/<code>` | Gift certificate with the activation sheet and the code filled in |
| `/promo/<id>` | The giveaway screen, or the promotion page for other banners |

The server must list these paths in `/.well-known/apple-app-site-association`
(see `waiting-backend-endpoints/gift-cards.md`).

### Designer's pictures

Empty states, the Home «Полезное» tiles and gift occasion stickers have
named slots. Put a PNG named as in the design doc (for example
`empty_cart.png`, `tile_gift_card.png`, `occasion_baby.png`) into
`assets/illustrations/` and it appears in the next build; until then the
screen keeps its icon. Names and sizes: `Illustrations` in
`lib/widgets/ui/app_illustration.dart`.

## Quality checks

```bash
flutter analyze
flutter test
flutter build apk --debug
```

The generated debug APK is written to
`build/app/outputs/flutter-apk/app-debug.apk`.

## Project structure

```text
lib/
  config/       Build flags (AppConfig)
  models/       Data models
  providers/    Application state
  screens/      Storefront, account, wallet, gift and giveaway screens
  services/     API clients (Http + Mock), pending deep links
  theme/        YO market tokens: colours, type, spacing
  widgets/      Shared UI (widgets/ui), home, gift, orders
test/           Widget and unit tests
waiting-backend-endpoints/  Backend specs for endpoints not yet on the server
design-referrences/  Design references and review screenshots
dev-memory/          Short engineering change records
```
