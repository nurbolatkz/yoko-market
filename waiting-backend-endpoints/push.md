# Push-уведомления: отправка с сервера

**Статус:** приложение готово, ждёт Firebase-проект и отправку с бэкенда.
**В приложении:** включается, когда в сборке есть ключи Firebase (`--dart-define`, см.
«Сборка»). Без них push выключен, приложение работает как раньше.
**Связано:** лента уведомлений и события — [notifications.md](notifications.md).

## Что уже есть

| Где | Что |
|---|---|
| Django | `POST /mobile/push-token` `{token, platform}` и `DELETE` — токен в Redis 90 дней (`yokosun:push_token:<user>:<platform>`) |
| Приложение | Firebase Messaging; токен уходит в `POST /mobile/push-token` с `platform: "fcm"` (на iOS тоже FCM-токен — APNs Firebase берёт на себя) |
| Приложение | При выходе и удалении аккаунта — `DELETE /mobile/push-token`, токен на телефоне удаляется |
| Приложение | Разрешение спрашивает после первого заказа («Сообщим, когда заказ в пути»), не при запуске; ещё — Настройки › «Push-уведомления» |
| Приложение | Нажатие на push открывает заказ, сертификат, розыгрыш/акцию, кошелёк или ленту — по `data` (ниже) |
| Приложение | Push при открытом приложении — баннер сверху с «Открыть» и обновление ленты |

**Нет:** отправки. Токены копятся, но ничего не уходит.

## Что нужно сделать

### 1. Firebase-проект (один раз)
1. Создать проект в Firebase Console, добавить приложения:
   Android `kz.yokosun.yokomarket`, iOS `kz.yokosun.yokomarket`.
2. iOS: загрузить в Firebase APNs-ключ (`.p8`, Apple Developer › Keys › Apple Push
   Notifications service), Team ID `3FN24Z2N6L`.
3. Передать разработчику приложения 5 значений для сборки (не секретные, но не в git):
   `apiKey`, `projectId`, `messagingSenderId`, `appId` Android, `appId` iOS.
4. Для сервера — service account JSON с ролью «Firebase Cloud Messaging API Admin».
   Хранить в секретах сервера, не в репозитории.

### 2. Отправка: FCM HTTP v1
`FCM_SERVER_KEY` в настройках — от legacy API, Google его закрыл. Нужен HTTP v1:
`POST https://fcm.googleapis.com/v1/projects/<projectId>/messages:send`, OAuth-токен
из service account (`google-auth`, scope `https://www.googleapis.com/auth/firebase.messaging`).

```json
{
  "message": {
    "token": "<FCM-токен из Redis>",
    "notification": {
      "title": "Заказ A-1042 в пути",
      "body": "Курьер выехал. Доставим сегодня до 20:00."
    },
    "data": {
      "type": "order_status",
      "order_id": "8f1c…",
      "order_number": "A-1042",
      "notification_id": "…"
    },
    "android": { "priority": "high" },
    "apns": { "payload": { "aps": { "sound": "default" } } }
  }
}
```

### 3. Формат `data` — куда ведёт нажатие
Все значения — строки (так требует FCM).

| `type` | Поля | Откроется |
|---|---|---|
| `order_status` | `order_id`, `order_number` | экран заказа (нет такого — «Мои заказы») |
| `gift_card` | `link`: `https://app.yoko-sun.kz/gift/<код>` | сертификат с активацией; без `link` — кошелёк |
| `promo` | `link`: `https://app.yoko-sun.kz/promo/<id>` или `promo_id` | розыгрыш или страница акции |
| `cashback` | — | кошелёк |
| любой другой | — | лента «Уведомления» |

`link` имеет приоритет над `type`. `notification_id` — id записи в ленте, чтобы
приложение могло отметить её прочитанной.

### 4. Ошибки токенов
- Ответ `404 UNREGISTERED` или `400 INVALID_ARGUMENT` про токен — удалить ключ из Redis.
- Ошибка отправки не должна ломать смену статуса заказа: отправлять после
  `transaction.on_commit`, лучше фоновой задачей.

### 5. Несколько телефонов (желательно)
Сейчас ключ `push_token:<user>:fcm` хранит один токен — второй телефон затирает
первый. Лучше Redis set на пользователя (`SADD`, срок 90 дней) и `DELETE` с телом
`{token}`, чтобы выход на одном телефоне не отключал другой. Приложение уже шлёт
токен при каждом входе и при смене токена Firebase, менять его не нужно.

## Сборка приложения с push

```bash
flutter build apk \
  --dart-define=FIREBASE_API_KEY=… \
  --dart-define=FIREBASE_PROJECT_ID=… \
  --dart-define=FIREBASE_SENDER_ID=… \
  --dart-define=FIREBASE_ANDROID_APP_ID=… \
  --dart-define=FIREBASE_IOS_APP_ID=…
```

iOS: в Xcode у Runner уже включены Push Notifications (`aps-environment`) и Background
Modes › Remote notifications. В App ID на Apple Developer включить Push Notifications.

## Как проверить
1. Сборка с ключами → войти, оформить заказ → «Включить уведомления» → разрешить.
2. В Redis появился `yokosun:push_token:<user>:fcm`.
3. Отправить тестовый push из Firebase Console на этот токен — пришёл, иконка в
   строке состояния Android красная.
4. Сменить статус заказа в дашборде → push «Заказ … в пути», нажатие открывает заказ.
5. Приложение открыто → сменить статус → сверху баннер, «Открыть» ведёт в заказ.
6. Выйти из аккаунта → ключа в Redis нет, push больше не приходят.
