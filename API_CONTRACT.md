# API Contract — Yo Market Mobile

Этот файл — единственный источник правды о контракте между Flutter-приложением и бэкендом.

**Статусы:**
- `ready` — эндпоинт существует и работает
- `awaiting-backend` — эндпоинт ещё не реализован; приложение использует Mock-реализацию
- `partial` — эндпоинт существует, но возвращает не все поля из контракта ниже

Базовый URL: `https://<host>/api` (из `AppConfig.baseUrl`)  
Авторизация (где указано): заголовок `Authorization: Bearer <access_token>`

---

## Сводная таблица эндпоинтов

| Метод | Путь | Авторизация | Используется в | Статус |
|---|---|---|---|---|
| GET | `/my-orders` | Bearer | OrdersScreen, ProfileScreen | ready |
| GET | `/my-orders/{id}` | Bearer | OrderDetailScreen, ReorderScreen | partial (нет variant_id) |
| GET | `/products/{id}` | нет | ReorderScreen (параллельные запросы) | ready |
| DELETE | `/auth/account` | Bearer | DeleteAccountScreen | ready |
| PATCH | `/profile` | Bearer | ProfileSetupScreen, PersonalDataScreen | ready |
| POST | `/support/account-recovery` | нет | AccountRecoveryScreen | awaiting-backend |
| GET | `/settings/delivery` | нет | DeliveryInfoScreen, Checkout, Home | partial (нет `schedule`, `express`, `pickup_points`) |
| POST | `/checkout/estimate` | Bearer | Cart, Checkout | partial (нет `delivery_type`, `delivery.eta`, `delivery.express`, `gift_*`) |
| POST | `/checkout` | Bearer | Checkout | partial (нет `delivery_type`, `pickup_point_id`, `use_gift_balance`) |
| GET | `/profile` | Bearer | Profile, PersonalDataScreen | partial (нет `birth_date`, `children`) |
| POST | `/profile/referral-code` | Bearer | InviteScreen, Profile | ready (нужен формат кода из 4 символов) |
| GET | `/profile/referral-stats` | Bearer | InviteScreen | ready |
| POST | `/profile/activate-referral` | Bearer | InviteCodeScreen, Cart | ready |
| GET | `/referral/invite/{code}` | — | InviteWelcomeScreen | awaiting-backend |
| GET | `/banners` | нет | Home (hero, «Специальные предложения») | partial (нет `placement`, `image_kind`, `illustration_url` — ожидает бэкенд) |
| GET | `/products` — sort/фильтры каталога | нет | CategoryProductsScreen, Home («Хиты продаж», «Новинки») | partial (только `sort=popular`; фильтров нет) |
| GET | `/products/facets` | нет | CategoryProductsScreen (фильтр) | ожидает бэкенд |
| GET | `/loyalty/rules` | нет | YoCoin, Wallet, Profile, Home | partial (старая форма уровней; нужна месячная модель) |
| GET | `/wallet` | Bearer | WalletScreen, Profile, Checkout | awaiting-backend |
| GET | `/wallet/history` | Bearer | WalletScreen | awaiting-backend |
| POST | `/gift-cards/activate` | Bearer | WalletScreen (шит активации) | awaiting-backend |
| GET | `/gift-cards/designs` | нет | GiftPurchaseScreen (шаг «Дизайн и сумма») | awaiting-backend |
| POST | `/gift-cards/purchase` | Bearer | GiftPurchaseScreen | awaiting-backend (после интеграции оплаты) |
| GET | `/gift-cards/{id}` | Bearer | GiftPurchaseScreen («Я оплатил — проверить») | awaiting-backend |
| GET | `/gift-cards/sent` | Bearer | GiftCardScreen | awaiting-backend |
| GET | `/giveaways` | Bearer (необязателен) | GiveawaysScreen (Профиль › «Розыгрыши») | awaiting-backend |
| GET | `/giveaways/{id}` | Bearer (необязателен) | GiveawayScreen | awaiting-backend |
| POST | `/giveaways/{id}/join` | Bearer | GiveawayScreen («Участвовать») | awaiting-backend |

> Добавляй строку в таблицу при каждом новом эндпоинте. Ниже размещай полное описание секцией.

---

---

### GET /my-orders

**Статус:** ready  
**Авторизация:** Bearer token  
**Используется в:** OrdersScreen, ProfileScreen (_ReorderButton — последний delivered)

#### Запрос
Нет тела. Query-параметры отсутствуют (лимит: последние 20 заказов).

#### Успешный ответ (200)
```json
[
  {
    "id": "uuid",
    "order_number": "A-1098",
    "status": "delivered",
    "total_amount": 11980,
    "items": [
      {
        "product_id": "uuid",
        "name": "Подгузники Huggies Elite Soft",
        "qty": 2,
        "price": 5990,
        "brand": "yoko"
      }
    ],
    "address": "Алматы, ул. Абая 1, кв 5",
    "created_at": "2026-10-01T10:00:00+06:00",
    "promo_code_used": null,
    "promo_discount": 0,
    "bonus_used": 0
  }
]
```

> ⚠️ **partial**: поле `product_id` присутствует с момента запуска checkout_service v2.
> Старые заказы содержат только `{name, qty, price, brand}`.
>
> ❌ **Отсутствует `variant_id`** — см. требование ниже.

---

### ТРЕБОВАНИЕ БЭКЕНДУ: добавить `variant_id` в ответ /my-orders и /my-orders/{id}

**Статус:** awaiting-backend  
**Затрагивает:** `GET /my-orders`, `GET /my-orders/{id}`

В массиве `items` каждого заказа необходимо возвращать:

```json
{
  "product_id": "uuid-основного-товара-или-группы",
  "variant_id": "uuid-конкретного-варианта-размера",
  "name": "Подгузники YokoSun",
  "size": "M",
  "qty": 2,
  "price": 5990,
  "brand": "yoko"
}
```

**Почему:** сейчас `product_id` в JSONB хранит UUID конкретной строки `Product`
(которая и является вариантом размера), что достаточно для ReorderScreen.
Однако явный `variant_id` + `size` позволит:
- надёжно определять размер без парсинга имени (который ломается при нестандартных названиях);
- корректно работать при будущей нормализации схемы (отдельная таблица вариантов);
- избавиться от поиска-по-имени в _searchFallback.

**Текущий workaround в приложении:**
- новые заказы (есть `product_id`): `GET /products/{product_id}` возвращает нужный вариант напрямую, т.к. `product_id` = строка конкретного размера;
- старые заказы (нет `product_id`): поиск по `GET /products?search=<имя без размера>`, затем парсинг размера из имени через суффиксы (S/M/L/XL/XXL/XXXL/NB/ONE); при неоднозначности показывается ChipGroup для ручного выбора.

#### Коды ошибок
| Код | Тело | Когда |
|---|---|---|
| 401 | `{"detail": "unauthorized"}` | Невалидный / истёкший токен |

---

### GET /my-orders/{id}

**Статус:** partial  
**Авторизация:** Bearer token  
**Используется в:** OrderDetailScreen, ReorderScreen (через OrdersProvider.getOrder)

Возвращает одну запись в том же формате, что и элемент списка `/my-orders`.

#### Коды ошибок
| Код | Тело | Когда |
|---|---|---|
| 401 | `{"detail": "user_not_found"}` | Невалидный токен |
| 404 | `{"detail": "order_not_found"}` | Заказ не существует или не принадлежит пользователю |

---

### GET /products/{id}

**Статус:** ready  
**Авторизация:** нет (публичный)  
**Используется в:** ReorderScreen (параллельные запросы для каждой позиции заказа)

#### Успешный ответ (200)
```json
{
  "id": "uuid",
  "name": "Подгузники Huggies Elite Soft",
  "price": 5990,
  "promo_price": null,
  "stock_qty": 15,
  "is_active": true,
  "size": "M",
  "category": "Подгузники",
  "brand": "yoko",
  "description": "...",
  "images": [{"url": "https://..."}],
  "variants": [
    {"id": "uuid2", "size": "S", "price": 5490, "stock_qty": 8}
  ]
}
```

#### Коды ошибок
| Код | Тело | Когда |
|---|---|---|
| 404 | `{"detail": "not_found"}` | Товар удалён или не существует |

> ReorderScreen обрабатывает 404: позиция считается недоступной.

---

### DELETE /auth/account

**Статус:** ready  
**Авторизация:** Bearer token  
**Используется в:** DeleteAccountScreen

Мягкое удаление аккаунта: анонимизирует PII пользователя.  
Заказы в статусах `pending_payment`, `confirmed`, `payment_received`, `shipped` **блокируют** удаление — клиент проверяет это заранее и не показывает кнопку, бэкенд вернёт 400.

#### Запрос
Тело отсутствует.

#### Успешный ответ (200)
```json
{"ok": true, "deleted": true}
```

#### Коды ошибок
| Код | Тело | Когда |
|---|---|---|
| 400 | `{"detail": "active_orders"}` | Есть заказы в статусе pending_payment / confirmed / payment_received / shipped |
| 401 | `{"detail": "unauthorized"}` | Невалидный / истёкший токен |

> Клиент перед запросом показывает экран подтверждения + OTP-проверку.  
> После успешного ответа: клиент очищает токены, корзину, избранное, адреса.

---

---

### POST /support/account-recovery

**Статус:** awaiting-backend  
**Авторизация:** нет (публичный)  
**Используется в:** AccountRecoveryScreen  
**Mock-флаг:** `MOCK_RECOVERY=true` (по умолчанию `true`)

#### Запрос
```json
{
  "order_number": "A-1098",
  "contact": "+77771234567"
}
```

#### Успешный ответ (200)
```json
{"ok": true}
```

#### Коды ошибок
| Код | Тело | Когда |
|---|---|---|
| 400 | `{"detail": "invalid_input"}` | Пустые или некорректные поля |
| 429 | `{"detail": "too_many_requests"}` | Слишком частые запросы |

---

### PATCH /profile

**Статус:** ready  
**Авторизация:** Bearer token  
**Используется в:** ProfileSetupScreen, PersonalDataScreen  

#### Запрос
```json
{
  "full_name": "Айгерим Сейткали",
  "city": "almaty"
}
```

> Поле `city` — это `code` из GET /checkout/cities (например `"almaty"`). Бэкенд сохраняет `user.city = code` и автоматически подбирает `user.branch_id` по активным филиалам.

> **Ответ PATCH** возвращает `{"ok": true, "referral_applied": false}` — не UserProfile. Клиент вызывает GET /profile следом, чтобы получить обновлённые данные.

#### Успешный ответ (200)
```json
{"ok": true, "referral_applied": false}
```

#### Коды ошибок
| Код | Тело | Когда |
|---|---|---|
| 401 | `{"detail": "unauthorized"}` | Невалидный токен |

---

# Релиз 1.2–1.3: новый дизайн, доставка, промокод друга, подарочные карты

**Принцип:** UI сначала работает на существующих эндпоинтах. Все новые поля в существующих ответах — **необязательные**: если поля нет, приложение скрывает соответствующий блок (ничего не ломается). Для новых эндпоинтов (`/wallet`, `/gift-cards/*`, `/giveaways/*`) приложение использует Mock-реализацию, пока статус — `awaiting-backend`.

**Деньги:** все суммы — целые тенге (`int`). Клиент никогда не считает итог сам — только из `POST /checkout/estimate`.

**Время:** все даты и время — по Алматы (`Asia/Almaty`). Дату доставки считает **сервер** (с учётом графика, cut-off и праздников); клиент только показывает.

---

### GET /settings/delivery — новые поля

**Статус:** partial (существующие поля `orders_enabled`, `free_delivery_threshold`, `cities`, `payment_methods` — без изменений)  
**Авторизация:** нет  
**Используется в:** DeliveryInfoScreen (блок «График работы»), Home (плитка доставки), Checkout (самовывоз, экспресс)

> ⚠️ Значения ниже — **пример**. Реальные цифры зависят от ответов бизнеса (вопросы по доставке в работе).

#### Успешный ответ (200) — добавить
```json
{
  "schedule": [
    {"weekday": 1, "label": "Пн", "works": true,  "from": "10:00", "to": "20:00", "same_day_cutoff": "14:00"},
    {"weekday": 2, "label": "Вт", "works": true,  "from": "10:00", "to": "20:00", "same_day_cutoff": "14:00"},
    {"weekday": 3, "label": "Ср", "works": true,  "from": "10:00", "to": "20:00", "same_day_cutoff": "14:00"},
    {"weekday": 4, "label": "Чт", "works": true,  "from": "10:00", "to": "20:00", "same_day_cutoff": "14:00"},
    {"weekday": 5, "label": "Пт", "works": true,  "from": "10:00", "to": "20:00", "same_day_cutoff": "14:00"},
    {"weekday": 6, "label": "Сб", "works": true,  "from": "10:00", "to": "18:00", "same_day_cutoff": "12:00"},
    {"weekday": 7, "label": "Вс", "works": false, "from": null,    "to": null,    "same_day_cutoff": null}
  ],
  "schedule_note": "Заказы после 14:00 доставляем на следующий рабочий день",
  "express": {
    "enabled": true,
    "fee": 1500,
    "duration_label": "за 2–3 часа",
    "hours_label": "Ежедневно 09:00–17:00"
  },
  "pickup_points": [
    {"id": 1, "city": "almaty", "address": "Алматы, Бухтарминская 24/3", "hours_label": "Пн–Сб 10:00–20:00", "ready_in_label": "через 2 часа"}
  ]
}
```

| Поле | Если отсутствует |
|---|---|
| `schedule`, `schedule_note` | Блок «График работы» скрыт |
| `express` / `express.enabled=false` | Экспресс нигде не показывается |
| `pickup_points` пустой | Опция «Самовывоз» скрыта |

---

### POST /checkout/estimate — новые поля

**Статус:** partial  
**Авторизация:** Bearer token  
**Используется в:** CartScreen, CheckoutScreen («Оплата»)

#### Запрос — добавить
```json
{
  "items": [{"product_id": "123", "name": "…", "qty": 1, "price": 6400}],
  "address": "Алматы, Бухтарминская 24/3",
  "bonus_used": 0,
  "promo_code": "DAUR",
  "delivery_type": "standard",
  "pickup_point_id": null,
  "use_gift_balance": true
}
```

| Поле | Значения | По умолчанию |
|---|---|---|
| `promo_code` | Скидочный промокод **или** 4-символьный код друга — сервер сам определяет тип | нет |
| `delivery_type` | `standard` \| `express` \| `pickup` | `standard` |
| `pickup_point_id` | `id` из `/settings/delivery → pickup_points`, только при `pickup` | `null` |
| `use_gift_balance` | Списать подарочный баланс | `false` |

#### Успешный ответ (200) — добавить
```json
{
  "subtotal": 6400,
  "promo_discount": 0,
  "promo_type": "referral",
  "promo_message": "Код DAUR применён: +1 000 YoCoin после первого заказа",
  "promo_error": null,
  "bonus_applied": 0,
  "gift_balance_available": 20000,
  "gift_applied": 6400,
  "bonus_to_earn": 140,
  "items_total": 6400,
  "order_total": 0,
  "delivery": {
    "type": "standard",
    "status": "free",
    "fee": 0,
    "free_above": 10000,
    "shortfall": 0,
    "eta": {
      "date": "2026-11-25",
      "from": "10:00",
      "to": "20:00",
      "label": "Понедельник, 25 ноября, 10:00–20:00",
      "short_label": "В понедельник",
      "off_hours_note": "Заказ оформлен в нерабочее время — доставим в первый рабочий день"
    },
    "express": {
      "available": true,
      "fee": 1500,
      "eta_label": "Сегодня до 18:00",
      "reason": null
    }
  }
}
```

| Поле | Смысл | Если отсутствует |
|---|---|---|
| `promo_type` | `discount` \| `referral` \| `gift` | Показывается только `promo_error` / скидка |
| `promo_message` | Зелёная строка под полем промокода | Строка скрыта |
| `gift_balance_available` | Сколько подарочного баланса есть у пользователя | Строка «Подарочный баланс» скрыта |
| `gift_applied` | Сколько списано подарочным балансом | 0 |
| `bonus_to_earn` | «Начисленные бонусы» в итогах корзины | Строка скрыта |
| `delivery.eta` | Дата доставки для выбранного `delivery_type` | Текст «Срок доставки подтвердит менеджер» |
| `delivery.eta.off_hours_note` | Подсказка, если заказ в нерабочее время | Скрыто |
| `delivery.express.available=false` + `reason` | Тумблер экспресса неактивен, под ним `reason` (например «Экспресс доступен с 09:00 до 17:00») | — |
| `delivery.express` отсутствует | Тумблер экспресса скрыт | — |

**Правила:**
- Бесплатная доставка от `free_above` действует только для `standard`; `express` всегда платный (уточняется у бизнеса).
- `order_total` уже включает доставку/экспресс и вычитает `promo_discount`, `bonus_applied`, `gift_applied`.

#### Коды ошибок (промокод не ломает расчёт — ошибка в `promo_error`, ответ 200)
| `promo_error` | Текст в UI |
|---|---|
| `invalid` | «Промокод не найден» |
| `own_code` | «Нельзя использовать свой код» |
| `already_referred` | «Код друга уже применён ранее» |
| `not_first_order` | «Код друга действует только на первый заказ» |
| `expired` | «Срок действия промокода истёк» |
| `too_many_attempts` | «Слишком много попыток, попробуйте через час» |

---

### POST /checkout — новые поля

**Статус:** partial  
**Авторизация:** Bearer token  
**Используется в:** CheckoutScreen («Оплата»)

#### Запрос — добавить
Те же поля, что в `estimate`: `promo_code`, `delivery_type`, `pickup_point_id`, `use_gift_balance`.

`payment_method`: `"freedompay"` | `"kaspi"` — способ, выбранный в «Оплата» (код из
`GET /settings/delivery` → `payment_methods`, только с `enabled: true`). Необязательное:
без поля — старое поведение. Подробно — `waiting-backend-endpoints/order-payment.md`.

`GET /settings/delivery` → `payment_methods[]`: `{code, name, url?, enabled, test_card?}`.
`enabled: false` — метод не показывается.

Доставка в `estimate`: `delivery.status` = `free` (fee 0) | `paid` (fee — фиксированная
цена из админки, сейчас 1 500 ₸ ниже порога 15 000 ₸). `order_total` уже включает `fee`.
С `paid` заказ можно оформить. `GET /settings/delivery` → `delivery_fee`.

После 201 с `payment_method: "freedompay"` приложение сразу вызывает
`POST /payment/init {order_id}` и открывает `payment_url`; статус берёт из
`GET /my-orders/{id}`.

#### Успешный ответ (201) — добавить
```json
{
  "order_number": "A-1042",
  "total": 0,
  "delivery_eta_label": "Понедельник, 25 ноября, 10:00–20:00",
  "off_hours_note": "Заказ оформлен в нерабочее время — доставим в первый рабочий день"
}
```

#### Коды ошибок — добавить
| Код | Тело | Когда |
|---|---|---|
| 422 | `{"detail": {"code": "express_unavailable", "reason": "…"}}` | Экспресс стал недоступен между estimate и checkout |
| 422 | `{"detail": {"code": "gift_balance_changed"}}` | Подарочный баланс изменился — клиент повторяет estimate |
| 400 | `{"detail": "invalid_payment_method"}` | Неизвестный `payment_method` |
| 400 | `{"detail": "payment_method_disabled"}` | Метод выключен (`enabled: false`) |

---

### Checkout на Django: что уже есть и что расходится (проверено 2026-11-30)

Приложение уже отправляет `promo_code` в `/checkout/estimate` и `/checkout` (Django его принимает) и показывает `promo_discount` / `promo_error`.

| Что | Django сейчас | Приложение | Нужно |
|---|---|---|---|
| Ключ идемпотентности | читает `idempotency_key` **из тела** | шлёт и заголовок `Idempotency-Key`, и поле в теле | ничего — работает с обоими |
| 409 активный заказ | `{"detail": "pending_order_exists"}` | понимает и строку, и `{"code","order_number","total"}` | вернуть `order_number` и `total`, чтобы диалог показал номер |
| 422 цены изменились | `{"detail": "price_changed", "server_total": N}` | при строке сам запрашивает новый estimate | можно оставить; лучше вернуть estimate в `detail` |
| 503 приём закрыт | `orders_disabled` | понимает `orders_disabled` и `b2c_orders_unavailable` | — |
| Способ оплаты | нет поля в заказе; `/settings/delivery.payment_methods` = только Kaspi Pay | показывает список как информацию, без выбора | `payment_method` в заказе — когда появится второй способ |
| Списание бонусов | максимум 50 % суммы товаров | показывает только `bonus_applied` | согласовать с правилом «до 100 %» (AGENTS.md) |

`promo_error` → текст: `promo_not_found` «Такого промокода нет — проверьте написание», `promo_expired` «Срок действия промокода истёк», `promo_not_started` «Промокод ещё не действует», `promo_usage_limit_reached` «Промокод больше недоступен», `promo_min_amount_not_met` «Сумма заказа меньше минимальной для этого промокода».

---

### GET /profile, PATCH /profile — новые поля

**Статус:** partial  
**Авторизация:** Bearer token  
**Используется в:** PersonalDataScreen («Мои данные»)

#### PATCH — запрос, добавить (все поля необязательные)
```json
{
  "birth_date": "1995-03-14",
  "children": [
    {"name": "Алихан", "birth_date": "2025-06-01", "sex": "m"}
  ]
}
```

#### GET — ответ, добавить
```json
{
  "phone": "+77003281388",
  "birth_date": "1995-03-14",
  "children": [{"id": 7, "name": "Алихан", "birth_date": "2025-06-01", "sex": "m"}]
}
```

> `phone` в «Мои данные» только для чтения. `sex`: `m` \| `f` \| `null`. Возраст ребёнка клиент показывает из `birth_date`.

---

### Реферальный код (существующие эндпоинты)

**Статус:** ready — `POST /profile/referral-code`, `GET /profile/referral-stats`, `POST /profile/activate-referral`  
**Используется в:** InviteScreen, Profile (баннер с кодом), InviteCodeScreen (после входа), Cart (поле промокода)

#### Изменение на бэкенде: формат кода
- **4 символа** из алфавита `ABCDEFGHJKMNPQRSTUVWXYZ23456789` (без `O 0 I 1 L`) — легко продиктовать и набрать.
- Генерирует сервер, уникальный, без пересечения со скидочными промокодами.
- Ввод нечувствителен к регистру; кириллические двойники (`А В С Е Н К М О Р Т Х`) сервер приводит к латинице.
- Бонусы обоим — **после первого оплаченного/доставленного заказа** друга (поэтому короткий код безопасен).
- Лимит ввода: 5 попыток в час на пользователя → `429 too_many_attempts`.
- `invite_link` можно оставить для обратной совместимости — новый UI показывает только код.

#### Ответ `POST /profile/referral-code` (без изменений по полям)
```json
{"referral_code": "DAUR", "invite_link": "https://…/invite/DAUR", "bonus_referrer": 300, "bonus_user": 1000}
```

> Суммы `bonus_referrer` / `bonus_user` — источник правды для текста «+1 000 YoCoin вам и другу». Клиент не хардкодит цифры.

---

### GET /referral/invite/{code}

**Статус:** awaiting-backend (SERVER-TASK-2026-12-09 › 7)  
**Авторизация:** нет  
**Используется в:** InviteWelcomeScreen — экран приглашённого после ссылки `/invite/<код>`

#### Успешный ответ (200)
```json
{"code": "AB12CD", "valid": true, "referrer_name": "Асель", "bonus_user": 1000, "bonus_referrer": 300}
```
> Нет ответа или старый сервер → приложение показывает «Друг» и 1 000 / 300.

#### Коды ошибок
| Код | Тело | Когда |
|---|---|---|
| 404 | `{"detail": "invalid_code"}` | Код не существует — приложение пишет «ссылка больше не действует» и не обещает бонус |

### Push `referral_bonus`
`data: {"type": "referral_bonus", "amount": "300", "friend_name": "Асель"}` — пригласившему после
**оплаты** первого заказа друга. Приложение показывает анимацию «+300 YoCoin» (и при открытом
приложении, и по нажатию на push).

---

### GET /products/{id}/reviews/eligibility

**Статус:** awaiting-backend (SERVER-TASK-2026-12-09 › 9)  
**Авторизация:** Bearer  
**Используется в:** ProductReviews (карточка товара) — форма отзыва только при `can_review: true`

```json
{"can_review": false, "reason": "not_delivered"}
```
`reason`: `not_purchased` | `not_delivered` | `already_reviewed`. `POST /products/{id}/reviews` — только с Bearer и доставленной покупкой: иначе 401 `auth_required` / 403 `not_purchased` | `not_delivered`.

---

### GET /banners — форматы для Home (YO market)

**Статус:** ожидает бэкенд. Проверено по коду `yoko-backend-django` (только чтение, 2026-11-27): модель `apps/banners/models.Banner` (`managed=False`, таблица `banner`) **не содержит** ни `placement`, ни `image_kind`, ни `illustration_url`; размещение задаётся только `is_active`, `sort_order`, `valid_from/valid_until`, `promo_type`.  
**Авторизация:** нет  
**Используется в:** Home — верхний баннер и блок «Специальные предложения»

Сейчас продакшн отдаёт 3 готовых баннера 1942×809 с текстом на изображении (`action_type: "none"`). Приложение показывает их целиком (без обрезки, текст не дублирует), блок «Специальные предложения» скрыт.

Предлагаемые **необязательные** поля (нужна миграция в схеме, которой владеет Alembic, и поддержка в Dashboard → «Баннеры»):

| Поле | Значения | Если отсутствует | Что делает приложение |
|---|---|---|---|
| `placement` | `hero` · `special` | `hero` | `special` → карточка «Специальные предложения» (по две в ряд) |
| `image_kind` | `ready` · `illustration` | `ready` | `ready`: изображение с текстом, показывается целиком, Flutter текст не рисует. `illustration`: изображение **без** текста, Flutter рисует `title`, `subtitle` и CTA слева |
| `illustration_url` | URL прозрачного PNG/WebP (~600 px) | — | Картинка справа в карточке «Специальные предложения». Это **отдельный** ассет: смысл `image_url` (баннер) не меняется |

CTA рисуется только если действие ведёт в существующее место приложения: `action_type: "category"` + `action_value` = название категории, или `action_type: "product"` + `action_value` = ID товара. Без действия кнопки нет; тап по баннеру открывает его детали (`GET /banners/{id}`).

`discount_badge` / `badge` («До −30%», «2+1») показываются только из данных баннера — приложение их не придумывает.

```json
{"id": "…", "title": "Уход за малышом", "subtitle": "Собери выгодный набор",
 "badge": "2+1", "placement": "special",
 "illustration_url": "https://dashboard.yoko-sun.kz/media/banners/offer_set_hygiene.webp",
 "action_type": "category", "action_value": "Салфетки", "promo_type": "promotion"}
```

Готовые иллюстрации клиента для загрузки через управление баннерами: `design-referrences/yo-market-2026-11/` (в продакшн автоматически не загружались).

---

### Условия на Home: кэшбэк и бесплатная доставка

**Кэшбэк «до N%»** — максимум `discount_pct` по уровням реального `GET /loyalty/rules` (в бэкенде это `cashback_pct` уровня; сейчас 5/5/7/**10**). Берётся из `HttpLoyaltyApi` независимо от `MOCK_LOYALTY`. Нет ответа → карточка без процента.

**Бесплатная доставка — число не показывается.** В бэкенде три разных источника порога, и ни один публичный не подтверждает, что получит покупатель:
- `GET /settings/delivery → free_delivery_threshold` = env `B2C_FREE_DELIVERY_THRESHOLD` (сейчас 10 000);
- checkout (`/checkout/estimate`, `/checkout`) берёт `app_settings.delivery_free_threshold`, а при её отсутствии — порог уровня пользователя;
- пороги уровней в `/loyalty/rules`: Новичок 15 000, Bronze 10 000, Silver/Gold 0.

**Нужно от бэкенда:** один подтверждённый источник (например, `/settings/delivery` возвращает то же значение, что использует checkout для гостя/нового пользователя). До этого карточка ведёт на «Доставка и оплата» с текстом «Условия доставки».

### Найдено при проверке: остатки в публичном каталоге

`GET /products` (публичный, без филиала) возвращает `stock_qty: 0` у всех 50 популярных товаров (2026-11-27). Приложение поэтому показывает кнопку «В корзину» неактивной на всех карточках Home и каталога. Нужно решение бэкенда: остатки по филиалу/городу пользователя или отдельный признак наличия.

---

### Каталог: сортировка, фильтры, фасеты

**Статус:** ожидает бэкенд (проверено по `apps/catalog/views.py`, 2026-11-29).  
**Используется в:** `CategoriesScreen`, `CategoryProductsScreen`, Home («Хиты продаж», «Новинки»).

Сейчас `GET /products` фильтрует только `category` и `search`, сортирует только `sort=popular`, всё остальное — по имени. Поэтому **«Хиты продаж» (`sort=sales`) и «Новинки» (`sort=new`) на Home сейчас фактически отсортированы по алфавиту.**

До готовности API приложение грузит товары категории (`/products?category=…&sort=popular&limit=500`) и сортирует/фильтрует на клиенте (`lib/models/catalog_query.dart`). После — те же параметры уйдут в запрос.

Необязательные параметры `GET /products` (AND, совместимо со старыми клиентами):

| Параметр | Значения |
|---|---|
| `sort` | `popular`, `name` (дефолт), `price_asc`, `price_desc` (по эффективной цене: `promo_price` или `price`, с учётом `branch_code`), `new` (сначала `is_new`, затем новее), `sales` (продажи за 90 дней, иначе `popularity_score`) |
| `subcategory` | Линейка, можно несколько: `subcategory=COMFORT&subcategory=PREMIUM` |
| `size` | `S`, `M`, `L`, `XL`…, можно несколько |
| `in_stock` | `true` → только `stock_qty > 0` |
| `price_min`, `price_max` | По эффективной цене |

Заголовок ответа `X-Total-Count` — число товаров под фильтром до `limit/offset` (+ `Access-Control-Expose-Headers: X-Total-Count`).

`GET /products/facets?category=…[&subcategory=…][&size=…][&in_stock=true]` — новый, публичный:

```json
{"total": 8,
 "subcategories": [{"name": "COMFORT", "count": 2}, {"name": "PREMIUM", "count": 4}],
 "sizes": [{"value": "S", "count": 2}, {"value": "M", "count": 3}],
 "price_min": 2340, "price_max": 8008, "in_stock_count": 0}
```
Фасет не учитывает собственный фильтр (для `subcategories` не применяется `subcategory`, для `sizes` — `size`), чтобы кнопка «Показать N товаров» была точной.

`GET /categories/public` — добавить `product_count` в категорию и в каждую подкатегорию (активные товары с `price > 0`).

**Данные, не код:** у 7 из 13 категорий нет фото (Сумки в роддом, Женская гигиена, Таблетки и соль для ПММ, Порошки, FemCare, Другие, ФАРМАЛАКТ) — загрузить в Dashboard; `stock_qty = 0` у 291 из 296 товаров — синхронизация остатков SalesDoctor.

---

### GET /loyalty/rules — месячная модель кэшбэка

**Статус:** partial — эндпоинт есть, но отдаёт старую форму (`tiers[].min/max/discount_pct`, `redemption.max_pct_of_order`). `HttpLoyaltyApi` понимает обе формы.  
**Авторизация:** нет  
**Используется в:** новые экраны «Мой кошелёк», карточка кэшбэка в профиле, плитка «Бонусы за покупку» на главной  
**Mock-флаг:** `MOCK_LOYALTY=true` (по умолчанию `true`) — цифры из Figma (AGENTS.md §9)

> Текущие экраны YoCoin (`YoCoinScreen`, `YoCoinHistoryScreen`) пока работают с реальным эндпоинтом через `YoCoinLegacyApi`, чтобы не показывать пользователям тестовые данные.

#### Успешный ответ (200) — новая форма
```json
{
  "tiers": [
    {"min_monthly_spend": 50000,  "percent": 3,  "label": "от 50 000 ₸"},
    {"min_monthly_spend": 100000, "percent": 5,  "label": "от 100 000 ₸"},
    {"min_monthly_spend": 200000, "percent": 10, "label": "от 200 000 ₸"}
  ],
  "max_pay_with_bonus_pct": 100,
  "registration_bonus": 1000,
  "referral_bonus": 300,
  "free_delivery_threshold": 10000
}
```

| Поле | Смысл |
|---|---|
| `tiers` | Уровни кэшбэка по сумме покупок **за календарный месяц**; YoCoin начисляются после окончания месяца |
| `max_pay_with_bonus_pct` | Сколько % заказа можно оплатить YoCoin (1 YoCoin = 1 ₸) |
| `registration_bonus` / `referral_bonus` | YoCoin за регистрацию / за приглашённого друга |
| `free_delivery_threshold` | Бесплатная доставка от этой суммы в зоне доставки |

> Текущий месяц (сколько потрачено, сколько до следующего уровня, предварительный кэшбэк) — в `GET /wallet → cashback`.

---

### GET /wallet

**Статус:** awaiting-backend  
**Авторизация:** Bearer token  
**Используется в:** WalletScreen («Мой кошелёк»), Profile (строка «Мой кошелёк»), Checkout  
**Mock-флаг:** `MOCK_WALLET=true` (по умолчанию `true`)

#### Успешный ответ (200)
```json
{
  "gift_balance": 20000,
  "gift_expires_at": "2027-11-23",
  "yocoin_balance": 1250,
  "cashback": {
    "month_label": "Ноябрь",
    "month_spent": 62500,
    "current_percent": 3,
    "next_percent": 5,
    "next_threshold": 100000,
    "left_to_next": 37500,
    "days_left": 7,
    "preview_amount": 1875
  }
}
```

> Подарочный баланс (₸) и YoCoin хранятся **раздельно**: подарочная карта — оплаченные деньги, YoCoin — бонус. `cashback` — предварительный кэшбэк за текущий месяц (см. AGENTS.md §9).

---

### GET /wallet/history

**Статус:** awaiting-backend  
**Авторизация:** Bearer token  
**Используется в:** WalletScreen (блок «История»)  
**Mock-флаг:** `MOCK_WALLET=true`

#### Запрос
Query: `?cursor=<id>&limit=20`

#### Успешный ответ (200)
```json
{
  "items": [
    {"id": 91, "kind": "gift",   "amount": 20000, "reason": "gift_card_activated", "title": "Подарок от Асель", "created_at": "2026-11-23T10:12:00+05:00"},
    {"id": 90, "kind": "gift",   "amount": -6400, "reason": "order_payment",       "title": "Заказ A-1042",     "created_at": "2026-11-22T18:40:00+05:00"},
    {"id": 88, "kind": "yocoin", "amount": 140,   "reason": "monthly_cashback",    "title": "Кэшбэк за октябрь", "created_at": "2026-11-01T00:05:00+05:00"},
    {"id": 85, "kind": "yocoin", "amount": 300,   "reason": "referral_reward",     "title": "Друг сделал первый заказ", "created_at": "2026-10-28T12:00:00+05:00"}
  ],
  "next_cursor": 84
}
```

`reason`: `gift_card_activated`, `order_payment`, `order_refund`, `monthly_cashback`, `referral_reward`, `registration_bonus`, `birthday_bonus`, `expired`, `manual`.

---

### POST /gift-cards/activate

**Статус:** awaiting-backend  
**Авторизация:** Bearer token  
**Используется в:** WalletScreen → шит «Активировать карту»  
**Mock-флаг:** `MOCK_WALLET=true`

#### Запрос
```json
{"code": "K7QM-29XT-H4PB"}
```
> Код 12 символов (тот же алфавит без `O 0 I 1 L`), дефисы необязательны. QR на карте содержит этот же код.

#### Успешный ответ (200)
```json
{
  "amount": 20000, "gift_balance": 20000, "expires_at": "2027-11-23",
  "from_name": "Асель", "message": "С днём рождения малыша!",
  "background": {"id": "berry", "label": "Ягода", "colors": ["#CC0966", "#E3222F"], "text": "light"},
  "occasion": {"id": "baby", "title": "Рождение малыша", "greeting": "С рождением малыша!", "image_url": null}
}
```
`background` и `occasion` — дизайн, выбранный дарителем (тот же формат, что в `GET /gift-cards/designs`); `null` для физических карт и карт без дизайна. Приложение переворачивает карту на этот дизайн при активации.

#### Коды ошибок
| Код | Тело | Текст в UI |
|---|---|---|
| 400 | `{"detail": "invalid_code"}` | «Карта не найдена — проверьте код» |
| 400 | `{"detail": "already_activated"}` | «Карта уже активирована» |
| 400 | `{"detail": "not_sold"}` | «Карта ещё не активна — обратитесь к продавцу» |
| 400 | `{"detail": "expired"}` | «Срок действия карты истёк» |
| 400 | `{"detail": "blocked"}` | «Карта заблокирована» |
| 429 | `{"detail": "too_many_attempts"}` | «Слишком много попыток, попробуйте через час» |

**Статусы карты на сервере:** `issued` → `sold` → `activated` → `partially_used` → `used`; а также `expired`, `blocked`. Физическая карта активируется только после статуса `sold`.

---

### GET /gift-cards/designs

**Статус:** awaiting-backend  
**Авторизация:** нет  
**Используется в:** GiftPurchaseScreen, шаг 1 «Дизайн и сумма» (чипы «Повод», кружки «Фон», живое превью карты)  
**Mock-флаг:** `MOCK_WALLET=true`

#### Успешный ответ (200)
```json
{
  "backgrounds": [
    {"id": "brand", "label": "YO market", "colors": ["#F25A1D", "#E3222F"], "text": "light"},
    {"id": "sunny", "label": "Солнце", "colors": ["#FFD425", "#FCAF03"], "text": "dark"}
  ],
  "occasions": [
    {"id": "birthday", "title": "День рождения", "greeting": "С днём рождения!", "image_url": "https://…/birthday.png"},
    {"id": "nauryz", "title": "Наурыз", "greeting": "Наурыз құтты болсын!", "image_url": null},
    {"id": "none", "title": "Без повода", "greeting": null, "image_url": null}
  ]
}
```
- Порядок в списках — порядок на экране; первый элемент выбран по умолчанию (сезонный повод можно поднять наверх).
- `colors` — 2 цвета градиента `#RRGGBB`; `text` — `light` (белый текст) или `dark`.
- `greeting` — надпись на карте; `null` — без надписи.
- `image_url` — стикер-иллюстрация повода (PNG с прозрачностью, ~400×400), картинки даст заказчик; пока `null` — приложение рисует иконку подарка.
- Неизвестный/битый цвет приложение заменяет на фирменный; при ошибке запроса мастер работает с фирменной картой без повода.

---

### POST /gift-cards/purchase

**Статус:** awaiting-backend (зависит от интеграции Kaspi / Halyk)  
**Авторизация:** Bearer token  
**Используется в:** GiftPurchaseScreen («Подарить сертификат»)  
**Mock-флаг:** `MOCK_WALLET=true`

#### Запрос
```json
{
  "amount": 20000,
  "recipient_phone": "+77011234567",
  "message": "С днём рождения малыша!",
  "payment_method": "freedompay",
  "background_id": "berry",
  "occasion_id": "baby",
  "recipient_name": "Асель",
  "sender_name": "Айгерим",
  "send_at": "2026-12-31T04:00:00Z"
}
```
- `amount` — один из номиналов: `5000`, `10000`, `20000`, `50000`.
- `payment_method` — `freedompay` (карта) или `kaspi`, из `GET /settings/delivery` › `payment_methods` (как в `POST /checkout`). Выключенный → 422 `payment_method_disabled`.
- `recipient_phone` необязателен: без него покупатель получает код, чтобы отправить сам.
- `background_id`, `occasion_id` — из `GET /gift-cards/designs`; необязательны (по умолчанию фирменный фон, без повода). Дизайн показывается получателю на странице подарка и в приложении при активации.
- `recipient_name`, `sender_name` — до 30 символов, необязательны. Попадают в сообщение получателю («Асель, Айгерим дарит вам сертификат…») и в `from_name` при активации.
- `send_at` — UTC, только вместе с `recipient_phone`; не раньше чем через 5 минут и не позже чем через 365 дней. Без него — отправка сразу после оплаты.

#### Успешный ответ (201)
```json
{"gift_card_id": 314, "status": "pending_payment", "amount": 20000, "payment_method": "freedompay", "payment_url": "https://…", "code": null, "share_url": null, "recipient_label": null}
```
> Приложение открывает `payment_url`: страница банка для `freedompay`, Kaspi Pay для `kaspi`. При выборе карты `kaspi_payment_url` не используется. После оплаты статус меняется на `sold` — приложение узнаёт это через `GET /gift-cards/{id}`.
> `code` и `share_url` возвращаются только после оплаты и только если `recipient_phone` не указан. Получатель с номером телефона получает SMS/push, баланс зачисляется при входе.

#### Коды ошибок
| Код | Тело | Когда |
|---|---|---|
| 422 | `{"detail": "invalid_amount"}` | Сумма не из списка номиналов |
| 422 | `{"detail": "invalid_phone"}` | `recipient_phone` не в формате `+7XXXXXXXXXX` |
| 422 | `{"detail": "message_too_long"}` | `message` длиннее 120 символов |
| 422 | `{"detail": "invalid_design"}` | Неизвестный `background_id` / `occasion_id` |
| 422 | `{"detail": "invalid_send_at"}` | `send_at` в прошлом, дальше 365 дней или без `recipient_phone` |
| 422 | `{"detail": "name_too_long"}` | `recipient_name` / `sender_name` длиннее 30 символов |

---

### GET /gift-cards/received

**Статус:** awaiting-backend (SERVER-TASK-2026-12-09 › 8)  
**Авторизация:** Bearer  
**Используется в:** MainScreen (при входе), GiftCardScreen › «Вам подарили», ReceivedGiftScreen

```json
[{"id": "0b6f…", "amount": 20000, "from_name": "Айгерим", "message": "С днём рождения!", "recipient_name": "Асель", "background": {"id": "berry", "colors": ["#CC0966", "#E3222F"], "text": "light"}, "occasion": {"id": "birthday", "title": "День рождения"}, "created_at": "2026-12-10T09:00:00Z"}]
```
> Только оплаченные и ещё не полученные, на номер текущего пользователя. 404 (старый сервер) → приложение считает список пустым.

### POST /gift-cards/{id}/claim

**Статус:** awaiting-backend  
**Авторизация:** Bearer (только получатель)  
Ответ — как у `POST /gift-cards/activate`. Ошибки: 409 `already_claimed`, 403 `not_recipient`, 422 `expired`.

### Push `gift_received`
`data: {"type": "gift_received", "gift_id": "<uuid>"}` → экран «Вам подарок».

`POST /gift-cards/purchase`: свой номер в `recipient_phone` → 422 `{"detail": "self_gift"}`.

---

### GET /gift-cards/{id}

**Статус:** awaiting-backend  
**Авторизация:** Bearer token (только покупатель карты)  
**Используется в:** GiftPurchaseScreen — каждые 5 с, после возврата из банка / Kaspi и по кнопке «Я оплатил — проверить»  
**Mock-флаг:** `MOCK_WALLET=true`

#### Успешный ответ (200)
```json
{
  "gift_card_id": 314,
  "amount": 20000,
  "status": "sold",
  "payment_url": null,
  "code": "K7QM29XTH4PB",
  "share_url": "https://app.yoko-sun.kz/gift/K7QM-29XT-H4PB",
  "recipient_label": null
}
```
`status`: `pending_payment` → `sold` (или `scheduled`, пока ждёт `send_at`) → `activated` / `partially_used` / `used` / `expired`.
`code` и `share_url` — только когда оплачено и получатель не указан (покупатель отправит сам).
Если указан `recipient_phone`, `code` = `null`, `recipient_label` = `"+7 701 ••• 45 67"`.

#### Коды ошибок
| Код | Тело | Когда |
|---|---|---|
| 404 | `{"detail": "not_found"}` | Нет такой карты или она куплена другим пользователем |

---

### GET /gift-cards/sent

**Статус:** awaiting-backend  
**Авторизация:** Bearer token  
**Используется в:** GiftCardScreen («Подарочный сертификат» → «Вы подарили»)  
**Mock-флаг:** `MOCK_WALLET=true`

#### Успешный ответ (200)
```json
[
  {"id": 314, "amount": 20000, "recipient_label": "Асель · +7 701 ••• 45 67", "status": "activated", "created_at": "2026-11-20T14:00:00+05:00", "send_at": null},
  {"id": 315, "amount": 5000, "recipient_label": "Данияр · +7 702 ••• 11 22", "status": "scheduled", "created_at": "2026-12-05T12:00:00+05:00", "send_at": "2026-12-31T04:00:00Z"}
]
```
`recipient_label` — имя получателя (если указано) и маска номера или «Ссылкой». Для `scheduled` приложение пишет «Отправим 31 декабря, 09:00».

---

### GET /giveaways/{id}

**Статус:** awaiting-backend  
**Авторизация:** Bearer token — необязателен (гость получает розыгрыш без билетов)  
**Используется в:** GiveawayScreen (плитка «Розыгрыш» на Главной, баннер-розыгрыш, ссылка `/promo/<id>`)  
**Mock-флаг:** `MOCK_GIVEAWAYS=true`

`id` — id баннера с `promo_type: giveaway`. Подробно — `waiting-backend-endpoints/giveaways.md`.

#### Успешный ответ (200)
```json
{
  "id": "41",
  "title": "Новогодний розыгрыш",
  "subtitle": "Покупайте подарки к празднику — и выиграйте годовой запас подгузников",
  "prize": "Годовой запас подгузников",
  "image_url": "https://…/giveaway.webp",
  "description": "Участвуют заказы с 1 по 15 декабря…",
  "status": "active",
  "ends_at": "2026-12-15T18:59:59Z",
  "draw_at": "2026-12-16T07:00:00Z",
  "join_required": true,
  "ticket_per_amount": 10000,
  "joined": true,
  "my_tickets": ["004217", "004380"],
  "rules": ["Нажмите «Участвовать» — получите первый билет", "+1 билет за каждые 10 000 ₸ в заказе"],
  "steps": [
    {"title": "Оформите заказ от 10 000 ₸", "text": "Каждые 10 000 ₸ — ещё один билет", "image_url": "https://…/step1.webp"},
    {"title": "Дождитесь итогов 16 декабря", "text": null, "image_url": null}
  ],
  "winners": [],
  "is_winner": false
}
```
- `status`: `active` → `drawing` (приём билетов закрыт) → `finished`.
- `my_tickets`, `joined`, `is_winner` — только для авторизованного; гостю `[]` / `false`.
- Экран — лендинг: `image_url` — обложка во всю ширину (квадрат или 4:5, **без текста на
  картинке** — заголовок, `subtitle` и приз приложение пишет само). `subtitle` — одна строка под
  заголовком (баннер `subtitle`), необязательно.
- `steps` — карточки «Как участвовать» («Шаг 1», «Шаг 2»…), `title` обязателен, `text` и
  `image_url` (16:10) — нет. Нет `steps` → карточки строятся из `rules` (каждое правило — шаг),
  нет и `rules` → из `join_required` и `ticket_per_amount`. Если есть и `steps`, и `rules`,
  `rules` показываются блоком «Условия».
- `winners` — после `finished`: `[{"name": "Динара С., +7 707 ••• 12 90", "ticket": "003512", "prize": "Коляска Joie Versatrax"}]` (телефон замаскирован).

#### Коды ошибок
| Код | Тело | Когда |
|---|---|---|
| 404 | `{"detail": "not_found"}` | Нет такого розыгрыша (или баннер не розыгрыш) — экран «Розыгрыш не найден» |

---

### POST /giveaways/{id}/join

**Статус:** awaiting-backend  
**Авторизация:** Bearer token  
**Используется в:** GiveawayScreen — кнопка «Участвовать» (только при `join_required` и `joined: false`)

Тело пустое. Ответ (200) — тот же объект, что `GET /giveaways/{id}`, с новым билетом в `my_tickets`. Повторный вызов идемпотентен: билет не добавляется, ответ тот же.

#### Коды ошибок
| Код | Тело | Когда |
|---|---|---|
| 409 | `{"detail": "giveaway_closed"}` | `status` не `active` |
| 404 | `{"detail": "not_found"}` | Нет такого розыгрыша |

---

### GET /giveaways

**Статус:** awaiting-backend  
**Авторизация:** Bearer token — необязателен  
**Используется в:** GiveawaysScreen (Профиль › «Розыгрыши»)

#### Успешный ответ (200)
Массив объектов как в `GET /giveaways/{id}` (без `description` и `rules` можно). Сначала `active` и `drawing` по `ends_at`, затем `finished` от новых к старым; завершённые — за последние 6 месяцев.

---

### POST /mobile/push-token
**Статус:** есть в Django · **Файл приложения:** `lib/services/push_service.dart`

Токен Firebase этого телефона. Приложение шлёт его после входа (если push разрешены),
после разрешения и при смене токена Firebase.

```json
{ "token": "<FCM registration token>", "platform": "fcm" }
```
Ответ: `{ "ok": true }`. `422` — нет `token` или неверный `platform`.

### DELETE /mobile/push-token
При выходе и удалении аккаунта, до сброса сессии. Ответ: `{ "ok": true }`.

Формат push (`data`) и отправка — `waiting-backend-endpoints/push.md`.

---

## Шаблон описания эндпоинта

```
### [МЕТОД] /путь/к/эндпоинту

**Статус:** awaiting-backend | ready | partial  
**Авторизация:** Bearer token / нет  
**Используется в:** ScreenName  

#### Запрос
\`\`\`json
// тело запроса (для POST/PATCH) или query-параметры (для GET)
\`\`\`

#### Успешный ответ (200)
\`\`\`json
// пример JSON
\`\`\`

#### Коды ошибок
| Код | Тело | Когда |
|---|---|---|
| 400 | `{"detail": "..."}` | … |
| 401 | `{"detail": "unauthorized"}` | Невалидный / истёкший токен |
| 404 | `{"detail": "not_found"}` | … |
```

---
