# Уведомления: лента, «прочитано», push

**Статус:** ожидает бэкенд · **Mock:** `MOCK_NOTIFICATIONS=true` (по умолчанию)
**Экраны:** Профиль (плитка «Уведомления» со счётчиком), `NotificationsScreen`

## Что уже есть в Django
- `POST /mobile/push-token` / `DELETE` — хранит FCM/APNs-токен в Redis 90 дней.
- `FCM_SERVER_KEY` в настройках.
- **Нет:** таблицы уведомлений, ленты, отправки push. Токены сохраняются, но ничего не отправляется.

## Модель (новая таблица `notifications`)
| Поле | Тип | Комментарий |
|---|---|---|
| id | uuid | |
| user_id | uuid FK | |
| type | enum | `order_status`, `cashback`, `gift_card`, `promo` |
| title | varchar(120) | Готовый текст на языке пользователя |
| body | varchar(500) | |
| order_id | uuid null | Для `order_status` |
| order_status | varchar null | Статус, на который сменился заказ |
| is_read | bool | default false |
| created_at | timestamptz | |

Хранить 90 дней. Миграция — через Alembic (схема в старом репозитории), модель в Django — `managed=False`.

## API
### GET /notifications
Query: `?limit=30&cursor=<id>`
```json
{
  "items": [
    {
      "id": "8f1c…",
      "type": "order_status",
      "title": "Заказ A-1042 в пути",
      "body": "Курьер выехал. Доставим сегодня до 20:00.",
      "created_at": "2026-11-20T09:00:00Z",
      "is_read": false,
      "order": { "id": "…", "order_number": "A-1042", "status": "shipped" }
    }
  ],
  "unread_count": 4,
  "next_cursor": "7a0d…"
}
```
Новые сверху. `order` — только у `order_status`.

### POST /notifications/read
```json
{ "ids": ["8f1c…"] }      // или
{ "all": true }
```
Ответ: `{ "unread_count": 3 }`. Чужие id игнорировать молча.

## Когда создавать (и отправлять push)
| Событие | Где в коде | Заголовок (пример) |
|---|---|---|
| Заказ → `confirmed` | `_update_order_status` | «Заказ A-1042 подтверждён» — «Менеджер отправил ссылку на оплату» |
| → `payment_received` | то же | «Оплата получена» |
| → `shipped` | то же | «Заказ A-1042 в пути» |
| → `delivered` | то же | «Заказ A-1042 доставлен» — «Оцените товары» |
| → `cancelled` | то же | «Заказ A-1042 отменён» + причина, если есть |
| Начислен месячный кэшбэк | задача начисления | «Кэшбэк за октябрь начислен» — «+1 250 YoCoin» |
| Активирована / использована подарочная карта | `/gift-cards/activate`, checkout | «Подарочная карта активирована» |

Создание записи и push — **после** коммита транзакции (`transaction.on_commit`), чтобы
не уведомлять о несохранённом изменении. Ошибка push не должна ломать смену статуса.

## Push
- FCM HTTP v1 (старый `FCM_SERVER_KEY` / legacy API Google закрыл — нужен service account).
- `data`: `{"type": "order_status", "order_id": "…", "notification_id": "…"}` — приложение откроет заказ.
- **Сторона приложения (ещё не сделано):** подключить Firebase Messaging, iOS APNs-ключ,
  запрос разрешения после первого заказа, отправка токена в `/mobile/push-token`.

## Как проверить
1. Сменить статус заказа в дашборде → запись в `GET /notifications`, `unread_count` +1.
2. `POST /notifications/read {"all": true}` → `unread_count = 0`.
3. Сборка с `MOCK_NOTIFICATIONS=false` → экран показывает реальные записи, нажатие открывает заказ.
