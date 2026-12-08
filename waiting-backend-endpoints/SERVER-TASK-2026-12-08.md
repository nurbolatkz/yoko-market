# Задача для сервера: включить заказы, оплату картой и остатки (08.12.2026)

Код на сервере в `main` уже есть, но в продакшене не работает. Проверено запросами к
`https://app.yoko-sun.kz/api/v1` 08.12.2026. Приложение (`yoko-market` main) готово:
сертификаты, розыгрыши, кошелёк, уведомления и лояльность по умолчанию ходят на сервер.

## Что видно сейчас

| Проверка | Сейчас | Нужно |
|---|---|---|
| `GET /settings/delivery` → `orders_enabled` | `false` | `true` (или правило для тестовых телефонов, п. 3) |
| `GET /settings/delivery` → `payment_methods` | только `kaspi` | `kaspi` + `freedompay` с `test_card` |
| `GET /payment/success` | 404 | 200 — коммиты FreedomPay не задеплоены |
| `GET /products?limit=500` | 129 товаров, **0** с `stock_qty > 0` | товары в наличии |
| `GET /giveaways` | `[]` | хотя бы один активный розыгрыш для проверки |
| `GET /banners` | ни у одного `promo_type: giveaway` | баннер розыгрыша (плитка на Главной берётся из него) |

## 1. Задеплоить `main`

В продакшене нет коммитов `7d69cc4` (FreedomPay), `34610ff` (FreedomPay в настройках),
`ada823f`, `3a02729` (seed_stock). Задеплоить текущий `main`, применить миграции,
перезапустить приложение.

Проверка: `curl -s -o /dev/null -w "%{http_code}" https://app.yoko-sun.kz/api/v1/payment/success` → не 404.

## 2. Переменные FreedomPay

В окружении сервера (не в git):

```
FREEDOM_MERCHANT_ID=<номер мерчанта>
FREEDOM_PAYMENT_SECRET_KEY=<секрет для платежей>
FREEDOM_TESTING_MODE=1
```

Без `FREEDOM_MERCHANT_ID` метод `freedompay` не попадает в `payment_methods`, и
приложение показывает только Kaspi. После перезапуска:

```bash
curl -s https://app.yoko-sun.kz/api/v1/settings/delivery | python3 -m json.tool
# payment_methods: [{"code":"kaspi",…}, {"code":"freedompay","name":"Банковская карта","test_card":{…}}]
```

В личном кабинете FreedomPay указать Result URL `https://app.yoko-sun.kz/api/v1/payment/callback`.

## 3. Включить приём заказов

Приложение берёт решение из публичного `GET /settings/delivery` → `orders_enabled` и при
`false` показывает «Приём заказов скоро откроется» **до** запроса на сервер. Поэтому
обход для `OTP_TEST_PHONES` в `checkout` из приложения сейчас не достижим.

Вариант А (проще, для тестов на всём сервере):

```bash
curl -X PATCH https://app.yoko-sun.kz/api/v1/settings/b2c \
  -H "Authorization: Bearer <super_admin token>" \
  -H "Content-Type: application/json" -d '{"orders_enabled": true}'
```

Вариант Б (только тестовые телефоны): в `delivery_settings` — если запрос пришёл с
мобильным токеном пользователя из `OTP_TEST_PHONES`, отдавать `orders_enabled: true`.
Приложение уже шлёт `Authorization` на этот запрос после входа.

## 4. Остатки

Все 129 товаров с `stock_qty = 0` — приложение показывает «Нет в наличии» и не даёт
купить. Это верное поведение приложения, данные нужно починить на сервере.

1. Запустить `python manage.py sync_sd_stock --dry-run` и посмотреть статистику:
   `sd_positions`, `updated`, `skipped`. Если `skipped` ≈ все позиции — товары не
   сопоставились по `sd_id` / `code_1c`, синхронизация обнуляет остатки.
2. Починить сопоставление (или склад/филиал в запросе к SalesDoctor), затем
   `python manage.py sync_sd_stock`.
3. Только для теста, пока синхронизация не починена:
   `python manage.py seed_stock --min 5 --max 50` и **выключить** cron
   `sync_sd_stock`, иначе он снова поставит нули.

Проверка: `curl -s "https://app.yoko-sun.kz/api/v1/products?limit=500"` — у товаров `stock_qty > 0`.

## 5. Тестовый розыгрыш

Плитка «Розыгрыш» на Главной и экран розыгрыша появляются, когда есть активный баннер с
`promo_type: giveaway`. Создать через `POST /admin/banners/{banner_id}/giveaway`:

```json
{
  "ends_at": "2026-12-31T23:59:00+05:00",
  "draw_at": "2027-01-05T12:00:00+05:00",
  "prize_description": "Годовой запас подгузников",
  "join_required": true,
  "ticket_per_amount": 10000,
  "winner_count": 1,
  "rules": ["1 билет за каждые 10 000 ₸ в заказе", "Итоги 5 января в 12:00"]
}
```

Баннер должен быть активным (`is_active`, даты `valid_from/valid_until`), `subtitle` —
текст приза (его показывает плитка).

## 6. Мелкие правки формата (желательно, приложение уже их обходит)

| Где | Сейчас | Лучше |
|---|---|---|
| `GET /gift-cards/designs` occasions | нет текста поздравления | `greeting_ru` («С днём рождения!»); пока приложение подставляет своё по id |
| `GET /gift-cards/designs` backgrounds | один `bg_color` | `colors: [start, end]` и `text: light|dark`; пока приложение делает градиент само |
| `POST /gift-cards/activate` | нет общего баланса | `gift_balance` — новый подарочный баланс |
| `GET /gift-cards/sent` | `recipient_name`, `recipient_phone` целиком | `recipient_label` с замаскированным телефоном |
| `GET /mobile/push-token` | один токен на пользователя | несколько телефонов (см. `push.md`) |

## Как проверить из приложения

1. Сборка без флагов `MOCK_*` (по умолчанию теперь сервер).
2. Главная: плитки «Подарочный сертификат» и «Розыгрыш».
3. Каталог: товары в наличии, кнопка «В корзину».
4. Оформление: способы оплаты Kaspi и «Банковская карта», для карты — подсказка с
   тестовой картой; оплата тестовой картой → заказ в «Мои заказы».

## 7. Оплата заказа (добавлено позже 08.12)

Kaspi на проде `enabled: false`, а поле `enabled` есть только на живом сервере, не в git.
Задача целиком — [order-payment.md](order-payment.md): включить Kaspi, закоммитить
`enabled`, принять `payment_method` в `POST /checkout`, HTML-страницы после оплаты,
автоотмена неоплаченных заказов по расписанию.
