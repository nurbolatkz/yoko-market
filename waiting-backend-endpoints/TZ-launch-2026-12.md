# ТЗ для бэкенда: что мешает запуску (декабрь 2026)

Проверено на живом сервере `https://dashboard.yoko-sun.kz/api/v1` **2 декабря 2026**
и по коду `yoko-backend-django` (ветка `main`, последний коммит `ea85065`).

Каждая задача: **что сломано** (с запросом, который это показывает) → **что сделать** →
**пример ответа** → **как проверить**. Полные контракты — в файлах этой папки и в
`API_CONTRACT.md`; здесь только то, что нужно сделать и в каком порядке.

Общие правила: суммы — целые тенге, даты — ISO 8601 UTC, ошибки — `{"detail": "<code>"}`,
авторизация — `Authorization: Bearer <access>`. **Новые поля в существующих ответах
добавлять, а не заменять старые**: в App Store может оставаться старая версия приложения.

## Сводка

| # | Задача | Приоритет | Статус на 02.12 |
|---|---|---|---|
| 1 | Остатки из SalesDoctor | **P0 — блокирует продажи** | 0 из 129 товаров в наличии |
| 2 | Вход через WhatsApp OTP | **P0 — блокирует вход** | нет на сервере |
| 3 | Включить приём заказов | **P0 — в день запуска** | `orders_enabled: false` |
| 4 | Правила лояльности (месячный кэшбэк) | P1 | старая схема 5/5/7/10 % |
| 5 | `GET /wallet`, `GET /wallet/history` | P1 | 404 |
| 6 | Новинки (`is_new`) | P1 — данные | 1 товар из 129 |
| 7 | Баннеры: контент | P2 — данные | эндпоинт работает ✓ |
| 8 | Уведомления о статусе заказа и push | P2 | лента 404; push не отправляются |
| 9 | Подарочные карты и «Подарить сертификат» | P2 | 404 (и `/gift-cards/designs` на 06.12) |
| 10 | Порог бесплатной доставки | бизнес-решение | 15 000 ₸ на сервере, 10 000 ₸ в Figma |
| 11 | Розыгрыши: билеты и итоги | P2 | 404 (06.12) |
| 12 | Ссылки `/gift/`, `/promo/`: AASA и страницы | P2 | в AASA только `/invite/*` (06.12) |

Уже исправлено и работает (проверено): `GET /banners` (был 500), `sort=sales` / `sort=new`,
`GET /products/facets`, `GET /categories/public`, `GET /support/tree`, `GET /checkout/cities`.

---

## 1. Остатки из SalesDoctor — P0

**Что сломано.** Ни одного товара в наличии — в приложении всё «Нет в наличии», кнопки
корзины неактивны, купить ничего нельзя.

```bash
curl -s 'https://dashboard.yoko-sun.kz/api/v1/products?limit=500' \
  | python3 -c "import json,sys; d=json.load(sys.stdin); print(len(d), sum(p['stock_qty']>0 for p in d))"
# 129 0
```

Причины (по коду):
- SalesDoctor отвечал 403 на запросы без `User-Agent`. Исправление уже в `main`:
  `apps/salesdoctor/client.py` — заголовок `User-Agent: SalesDoc/2.0` (коммит `ea85065`).
  **Нужно задеплоить.**
- Синхронизация остатков запускается **только вручную** — `POST /salesdoctor/sync-stock`
  (`apps/salesdoctor/views.py › sd_sync_stock`). Планировщика (cron / Celery beat) нет,
  поэтому даже после деплоя остатки не будут обновляться сами.

**Что сделать.**
1. Задеплоить `main` (коммит `ea85065`).
2. Проверить связь: `GET /salesdoctor/ping` и `GET /salesdoctor/status` (с токеном админа).
   Если в настройках не задан `SD_WAREHOUSE_SD_ID`, проверить список складов
   `GET /salesdoctor/warehouses` и задать склад YOKOMARKET (`SD_WAREHOUSE_SD_ID` или
   `SD_WAREHOUSE_CODE`) — иначе `sync_stock` берёт все активные склады.
3. Один раз запустить `POST /salesdoctor/sync-stock` и посмотреть ответ: `updated`,
   `sd_positions`, `fetch_errors` должны быть без ошибок.
4. Добавить периодический запуск: management-команда `sync_sd_stock` (вызывает
   `sync_stock(get_client())`), cron / systemd-таймер **каждые 15 минут**. Цены
   (`sync_prices`) — раз в час или по кнопке, как решит бизнес.
5. Если синхронизация упала 3 раза подряд — письмо/сообщение администратору
   (`sd_logs` уже пишет журнал).

**Пример ответа** (`GET /products?limit=1&in_stock=true`) — у товара появился остаток:
```json
[{"id": "be0d57b1-…", "name": "Таблетки для посудомоечной машины YokoSun, 100 шт.",
  "price": 10692, "stock_qty": 48, "size": "M", "subcategory": "…", "is_new": false}]
```

**Как проверить.**
```bash
curl -s 'https://dashboard.yoko-sun.kz/api/v1/products?limit=1&in_stock=true'   # не пустой массив
curl -s 'https://dashboard.yoko-sun.kz/api/v1/products/facets' | grep in_stock_count  # > 0
```
В приложении: на карточках появляется кнопка корзины, на Главной товары в наличии идут первыми.

---

## 2. Вход через WhatsApp OTP — P0

**Что сломано.** Вход работает только по SMS (Mobizon нестабилен). На сервере нет
отправки кода в WhatsApp: в коде Django нет ни одного упоминания WhatsApp.

```bash
curl -s -X POST .../auth/request-otp -H 'Content-Type: application/json' \
  -d '{"phone":"+77001234567","channel":"whatsapp"}'
# код уходит по SMS, поле channel игнорируется
```

**Что сделать** — полностью в [whatsapp-otp.md](whatsapp-otp.md). Коротко:
1. Владелец бизнеса: Meta Business, номер WhatsApp Business, шаблон `authentication`
   с кнопкой копирования кода (одобрение Meta).
2. `POST /auth/request-otp` принимает `channel: "whatsapp" | "sms"` (по умолчанию `sms` —
   старые версии приложения работают как раньше), отправляет через WhatsApp Cloud API;
   если у номера нет WhatsApp — отправляет SMS и возвращает `channel: "sms"`.
3. `POST /auth/verify-otp` — без изменений.

**Пример ответа** `POST /auth/request-otp`:
```json
{"ttl": 300, "resend_after": 60, "channel": "whatsapp"}
```
Нет WhatsApp у номера — код ушёл по SMS, сервер просто отвечает `channel: "sms"`
(приложение само поймёт, что просили WhatsApp, и напишет «отправили SMS»):
```json
{"ttl": 300, "resend_after": 60, "channel": "sms"}
```

**Как проверить.** Сборка приложения с `--dart-define=OTP_WHATSAPP=true`: экран кода пишет
«Проверьте WhatsApp», код приходит в WhatsApp; для номера без WhatsApp — «отправили SMS».

---

## 3. Включить приём заказов — P0, в день запуска

**Что сейчас.** `GET /settings/delivery` → `"orders_enabled": false`. Оформление в приложении
показывает «Приём заказов скоро откроется», заказ создать нельзя. Это флаг в админке,
не ошибка — включить, когда закрыты задачи 1 и 2 и проверена оплата Kaspi Pay.

**Как проверить.** `curl -s .../settings/delivery | grep orders_enabled` → `true`;
в приложении — тестовый заказ до экрана «Заказ оформлен».

---

## 4. Правила лояльности: месячный кэшбэк — P1

**Что сломано.** `GET /loyalty/rules` отдаёт старую схему:
- уровни Новичок / Bronze / Silver / Gold: 5 / 5 / 7 / 10 % от 0 / 20 000 / 50 000 / 150 000 ₸;
- оплата бонусами до 50 % заказа.

Утверждено в Figma (AGENTS.md §9): кэшбэк за календарный месяц — **3 % от 50 000 ₸,
5 % от 100 000 ₸, 10 % от 200 000 ₸**; оплата YoCoin **до 100 %**; 1 000 YoCoin за
регистрацию; 300 YoCoin за друга; бесплатная доставка от 10 000 ₸.

Профиль показывает «до 10 % кэшбэка» уже сейчас, а экран YoCoin — старые «Бронза / Серебро /
Золото» из этого ответа: клиент видит две разные программы.

**Что сделать** — подробно в [loyalty-level.md](loyalty-level.md).
1. Добавить в ответ новые поля (`tiers[].min_monthly_spend`, `tiers[].percent`,
   `max_pay_with_bonus_pct`, `registration_bonus`, `referral_bonus`,
   `free_delivery_threshold`). **Старые поля пока оставить** (`accrual`, `redemption`,
   `expiry`, `tiers[].min/max/discount_pct/key/label`): их читает экран YoCoin в текущей
   версии приложения. Убрать — после выхода версии, которая их не использует.
2. Пересчитать начисление: кэшбэк за месяц начисляется 1-го числа (cron 03:00 Алматы) по
   сумме оплаченных заказов прошлого месяца.
3. Ограничение списания в `/checkout/estimate` — по `max_pay_with_bonus_pct`.

**Пример ответа** (новые поля рядом со старыми):
```json
{
  "tiers": [
    {"min_monthly_spend": 50000, "percent": 3, "label": "от 50 000 ₸",
     "key": "bronze", "min": 50000, "max": 99999, "discount_pct": 3, "free_delivery_threshold": 10000},
    {"min_monthly_spend": 100000, "percent": 5, "label": "от 100 000 ₸",
     "key": "silver", "min": 100000, "max": 199999, "discount_pct": 5, "free_delivery_threshold": 10000},
    {"min_monthly_spend": 200000, "percent": 10, "label": "от 200 000 ₸",
     "key": "gold", "min": 200000, "max": null, "discount_pct": 10, "free_delivery_threshold": 0}
  ],
  "max_pay_with_bonus_pct": 100,
  "registration_bonus": 1000,
  "referral_bonus": 300,
  "free_delivery_threshold": 10000,
  "accrual": {"default_pct": 3, "min_order_amount": 0},
  "redemption": {"max_pct_of_order": 100},
  "expiry": {"coins_expire": false}
}
```

**Как проверить.** Профиль: лестница «3 % · 5 % · 10 %» с порогами из ответа;
экран YoCoin показывает те же уровни; в корзине можно оплатить YoCoin до 100 %.

---

## 5. `GET /wallet` и `GET /wallet/history` — P1

**Что сломано.** Оба 404. Приложение показывает кошелёк на демо-данных (в релизе — только
баланс и информационную лестницу уровней, без прогресса за месяц).

**Что сделать** — контракт в `API_CONTRACT.md › GET /wallet`, `GET /wallet/history`,
блок `cashback` — в [loyalty-level.md](loyalty-level.md). Всё считает сервер: потрачено
за месяц, текущий и следующий процент, сколько осталось, дней до конца месяца,
предварительный кэшбэк.

**Пример ответа** `GET /wallet`:
```json
{
  "yocoin_balance": 4200,
  "gift_balance": 0,
  "gift_expires_at": null,
  "cashback": {
    "month_label": "Декабрь",
    "month_spent": 62500,
    "current_percent": 3,
    "next_percent": 5,
    "next_threshold": 100000,
    "left_to_next": 37500,
    "days_left": 29,
    "preview_amount": 1875
  }
}
```
`GET /wallet/history?cursor=<id>&limit=20` (`id` и `next_cursor` — числа):
```json
{
  "items": [
    {"id": 92, "kind": "yocoin", "amount": 140, "reason": "monthly_cashback",
     "title": "Кэшбэк за ноябрь", "created_at": "2026-12-01T03:00:00+05:00"},
    {"id": 91, "kind": "yocoin", "amount": -2192, "reason": "order_payment",
     "title": "Заказ A-1051", "created_at": "2026-11-30T14:20:00+05:00"}
  ],
  "next_cursor": 90
}
```
`reason`: `gift_card_activated`, `order_payment`, `order_refund`, `monthly_cashback`,
`referral_reward`, `registration_bonus`, `birthday_bonus`, `expired`, `manual`.

**Как проверить.** Сборка с `--dart-define=MOCK_WALLET=false`: Профиль показывает
«Покупки за месяц: 62 500 ₸ из 100 000 ₸» и прогресс; жёлтая плашка «Демо-данные» в
кошельке исчезает.

---

## 6. Новинки — P1, данные

**Что сейчас.** `sort=new` работает, но флаг `is_new` стоит только у 1 товара из 129.
Полка «Новинки» на Главной показывает товары с `is_new=true`, поэтому её почти нет.

**Что сделать** (одно из двух, решает бизнес):
- отметить новинки в админке (`Product.is_new`), или
- считать автоматически: `is_new = created_at > now() - 30 дней` (в сериализаторе или
  ночной задачей).

**Как проверить.**
`curl -s '.../products?sort=new&limit=50' | grep -c '"is_new": true'` → несколько товаров;
на Главной появляется полка «Новинки».

---

## 7. Баннеры — P2, контент

Эндпоинт исправлен (500 → 200), поля `placement`, `image_kind`, `illustration_url` есть.
Сейчас 3 баннера, все `placement: "hero"`, `image_kind: "ready"`.
- Блок «Специальные предложения» на Главной пуст — нужны баннеры с `placement: "special"`.
- Для баннеров без текста на картинке — `image_kind: "illustration"` + `illustration_url`;
  заголовок и кнопку рисует приложение (`title`, `subtitle`, `action_type`, `action_value`).

Это работа контент-менеджера в админке, кода не требует.

---

## 8. Уведомления о статусе заказа и push — P2

`GET /notifications` → 404. Контракт, модель и когда отправлять push —
[notifications.md](notifications.md). Минимум к запуску: запись уведомления при смене
статуса заказа (`confirmed`, `shipped`, `delivered`, `cancelled`) и `GET /notifications`,
`POST /notifications/read`.

Push: приложение готово (Firebase Messaging, токен в `/mobile/push-token`, переходы по
нажатию). Нужны Firebase-проект с APNs-ключом и отправка через FCM HTTP v1 —
[push.md](push.md).

---

## 9. Подарочные карты и «Подарить сертификат» — P2

`/gift-cards/*` → 404. Полный контракт и вопросы бизнесу — [gift-cards.md](gift-cards.md).
Приложение готово (на демо-данных, в рабочих сборках скрыто до `MOCK_WALLET=false`):

| Эндпоинт | Зачем |
|---|---|
| `POST /gift-cards/activate` | Активация кода; в ответе дизайн дарителя (`background`, `occasion`) — карта «переворачивается» на него |
| `GET /gift-cards/designs` | Поводы и фоны для мастера подарка (меняются без релиза) |
| `POST /gift-cards/purchase` | Покупка через Kaspi: `amount`, получатель (ссылкой или по телефону), `background_id`, `occasion_id`, `recipient_name`, `sender_name`, `message`, `send_at` |
| `GET /gift-cards/{id}` | Статус оплаты; после оплаты `code` и `share_url` (если ссылку отправляет сам покупатель) |
| `GET /gift-cards/sent` | «Вы подарили», статус `scheduled` для отложенной отправки |

Что сделать кроме эндпоинтов:
- **Отправка получателю по номеру:** WhatsApp, если номер в нём есть, иначе SMS; при
  `send_at` — в это время (фоновая задача раз в минуту, `scheduled` → `sold`).
- **Webhook Kaspi:** оплата → `sold`; неоплаченная карта через 24 часа → `cancelled`.
- **Иллюстрации поводов** (`image_url`) — даст заказчик; пока `null`, приложение рисует иконку.

**Как проверить.** Сборка с `--dart-define=MOCK_WALLET=false`: «Подарочный сертификат» →
«Подарить» → три шага → Kaspi → код и ссылка; код активируется другим аккаунтом,
карта переворачивается на выбранный дизайн, баланс растёт.

Можно выпустить после запуска.

---

## 10. Порог бесплатной доставки — решение бизнеса

`GET /settings/delivery`: `free_delivery_threshold: 15000`, плюс `tier_thresholds`
(Новичок 15 000, Bronze 10 000, Silver/Gold 0). В Figma — бесплатно **от 10 000 ₸**
для всех. Приложение показывает то, что отдаёт сервер, — нужно выбрать одно значение
и выставить его в админке (и в `/loyalty/rules › free_delivery_threshold`).

---

## 11. Розыгрыши — P2

`/giveaways/*` → 404. Полный контракт, логика билетов и вопросы бизнесу —
[giveaways.md](giveaways.md). Розыгрыш = баннер с `promo_type: giveaway`, **id тот же**.
Сейчас в рабочих сборках баннер-розыгрыш открывается как обычная страница акции;
после `MOCK_GIVEAWAYS=false` — экран с отсчётом, «Ваши билеты» и итогами.

| Эндпоинт | Зачем |
|---|---|
| `GET /giveaways/{id}` | Приз, `ends_at`, `draw_at`, статус, мои билеты, правила, победители |
| `POST /giveaways/{id}/join` | «Участвовать» → первый билет (идемпотентно) |
| `GET /giveaways` | Профиль › «Розыгрыши»: идущие и завершённые |

Что сделать кроме эндпоинтов: модель билетов (6-значный номер внутри розыгрыша),
выдача билетов за оплаченный заказ и аннулирование при отмене, кнопка «Провести
розыгрыш» в админке (случайный билет, журнал), push при новых билетах и победителю.

**Как проверить.** Сборка с `--dart-define=MOCK_GIVEAWAYS=false`: плитка «Розыгрыш» →
«Участвовать» → билет; оплатить заказ → билеты добавились; после итогов — победитель
на экране и в Профиле › «Розыгрыши».

---

## 12. Ссылки `/gift/` и `/promo/` — P2, вместе с 9 и 11

Приложение уже ловит `https://app.yoko-sun.kz/invite/…`, `/gift/<код>` и `/promo/<id>`.
На Android работает после `assetlinks.json` (он уже нужен для `/invite/`). На iOS ссылка
откроется в браузере, пока путей нет в AASA. Сейчас (проверено 06.12):

```bash
curl -s https://app.yoko-sun.kz/.well-known/apple-app-site-association
# {"applinks": {"details": [{"appIDs": ["3FN24Z2N6L.kz.yokosun.yokomarket"],
#   "components": [{"/": "/invite/*"}]}]}}
```

Нужно:

```json
{"applinks": {"details": [{"appIDs": ["3FN24Z2N6L.kz.yokosun.yokomarket"],
  "components": [{"/": "/invite/*"}, {"/": "/gift/*"}, {"/": "/promo/*"}]}]}}
```
`/.well-known/apple-app-site-association` на `app.yoko-sun.kz`, `Content-Type:
application/json`, без редиректа.

Плюс страницы для тех, у кого нет приложения: `/gift/<код>` («Вам подарили
сертификат», код, кнопки магазинов) и `/promo/<id>` (приз, срок, кнопки магазинов,
`og:title` / `og:image` для превью в WhatsApp).

---

## Порядок работ

1. Задача 1 (деплой + синхронизация + cron) — без неё ничего нельзя купить.
2. Задача 2 (WhatsApp) — параллельно; зависит от одобрения шаблона в Meta.
3. Задачи 4 и 5 вместе (одна модель лояльности, один расчёт за месяц).
4. Задачи 6, 7, 10 — данные и решения бизнеса, можно в любой момент.
5. Задача 3 — в день запуска.
6. Задачи 8, 9, 11 и 12 — после запуска (12 — вместе с 9 и 11).
