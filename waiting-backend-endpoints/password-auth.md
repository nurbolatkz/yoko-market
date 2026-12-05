# Вход по паролю: регистрация, вход, сброс через WhatsApp / SMS

Статус: **ждёт бэкенд**. Приложение готово и работает на моке:
`--dart-define=PASSWORD_AUTH=true` включает новый вход, `MOCK_PASSWORD_AUTH=true`
(по умолчанию) — мок. Когда бэкенд готов — сборка с
`--dart-define=PASSWORD_AUTH=true --dart-define=MOCK_PASSWORD_AUTH=false`.

Сейчас в Django вход только по коду (`/auth/request-otp` → `/auth/verify-otp`,
`apps/auth/views.py`); пароль есть только у менеджеров (`orders/auth/login`).
Покупатели получают пароль как основной способ входа; код остаётся для
регистрации, сброса пароля и как запасной «Войти по коду».

Общие правила — как в `API_CONTRACT.md`: ошибки `{"detail": "<code>", ...}`,
телефон в E.164 (`+77012345678`), токены — те же, что отдаёт `/auth/verify-otp`.

## Сценарии (экраны приложения)

```
Телефон ──► POST /auth/check-phone
   ├─ exists=true  ──► Пароль ──► POST /auth/login ──► токены ──► Face ID / PIN
   │                     ├─ «Забыли пароль?» ──► код (purpose=reset)
   │                     │      ──► POST /auth/verify-code ──► ticket
   │                     │      ──► новый пароль ──► POST /auth/reset-password ──► токены
   │                     └─ «Войти по коду» ──► как сейчас (/auth/request-otp + /auth/verify-otp)
   └─ exists=false ──► код (purpose=register) ──► POST /auth/verify-code ──► ticket
                        ──► пароль ──► POST /auth/register ──► токены
                        ──► код приглашения, имя и город (как сейчас) ──► Face ID / PIN
```

## API

### POST /auth/check-phone
Есть ли покупатель с таким номером. Публичный, лимит как у `request-otp`.
```json
{"phone": "+77012345678"}
```
```json
{"exists": true, "has_password": true}
```
`has_password: false` — старый покупатель, входивший только по коду: приложение
предлагает «Войти по коду» и затем «Задайте пароль» (тот же `purpose: "reset"`).

### POST /auth/request-otp — добавить `purpose`
```json
{"phone": "+77012345678", "channel": "whatsapp", "purpose": "register"}
```
`purpose`: `login` (по умолчанию — старые версии приложения), `register`, `reset`.
Текст шаблона WhatsApp / SMS — по `purpose` («Код для регистрации…», «Код для
сброса пароля…»).

Канал (см. [whatsapp-otp.md](whatsapp-otp.md)): просили WhatsApp, у номера его
нет → отправить SMS и ответить `channel: "sms"` (или 422
`whatsapp_not_available` — приложение само повторит запрос с `channel: "sms"`).

**Повторы с растущей паузой** — считает сервер, по номеру и `purpose`:

| Запрос в окне 1 час | `resend_after` в ответе |
|---|---|
| 1-й | 60 |
| 2-й | 120 |
| 3-й | 300 |
| 4-й и далее | 429 `{"detail": "too_many_requests", "retry_after": <сек до конца окна>}` |

Ответ:
```json
{"ttl": 300, "resend_after": 120, "channel": "whatsapp"}
```

### POST /auth/verify-code — новый
Проверяет код для `register` / `reset`, **не** входит. Возвращает одноразовый
билет на следующий шаг.
```json
{"phone": "+77012345678", "code": "123456", "purpose": "reset"}
```
```json
{"ticket": "vc_7f3a…", "expires_in": 600}
```
Ошибки: `invalid_code` (422), `code_expired` (422), `too_many_attempts` (429 —
5 неверных кодов, код сгорает).

### POST /auth/register — новый
```json
{"phone": "+77012345678", "ticket": "vc_7f3a…", "password": "yoko2026a"}
```
Ответ — как у `/auth/verify-otp`:
```json
{"access_token": "…", "refresh_token": "…", "user": {"id": "…", "phone": "+77012345678", "full_name": null, "bonus_balance": 1000}}
```
Ошибки: `invalid_ticket` (422 — истёк / чужой / уже использован),
`phone_taken` (409), `weak_password` (422, см. правила).
Начислить `registration_bonus` из `/loyalty/rules`, как сейчас при первом входе.

### POST /auth/login — новый
```json
{"phone": "+77012345678", "password": "yoko2026a"}
```
Ответ — как у `/auth/verify-otp`. Ошибки:
- `invalid_credentials` (401) + `attempts_left` — неверный пароль (не говорить,
  есть ли номер: тот же ответ для неизвестного номера);
- `account_locked` (423) + `retry_after` — 5 неверных паролей подряд → блок на
  15 минут (вход по коду при этом работает);
- `no_password` (409) — у покупателя ещё нет пароля → приложение ведёт в «Задайте
  пароль».

```json
{"detail": "invalid_credentials", "attempts_left": 3}
```
```json
{"detail": "account_locked", "retry_after": 900}
```

### POST /auth/reset-password — новый
```json
{"phone": "+77012345678", "ticket": "vc_7f3a…", "password": "newpass2026"}
```
Ответ — как у `/auth/verify-otp`. **Отозвать все остальные refresh-токены** этого
покупателя (выход на других устройствах); сбросить счётчик ошибок пароля.
Ошибки: `invalid_ticket`, `weak_password`.

## Правила пароля (сервер — источник правды, приложение показывает те же)
- не меньше 8 символов;
- хотя бы одна буква и одна цифра;
- не совпадает с номером телефона.

Ошибка: `{"detail": "weak_password", "reason": "too_short" | "no_digit" | "no_letter" | "same_as_phone"}`.

## Хранение и безопасность
- Пароль — `User.set_password()` (PBKDF2 Django), никогда в логах.
- Коды и билеты — в Redis с TTL, билет одноразовый и привязан к телефону и `purpose`.
- В логах номер маскировать (`+7 ••• 56 78`).
- Лимиты: `check-phone` и `login` — не больше 10 запросов в минуту с IP.

## Face ID / PIN
Без изменений на сервере: после любого входа приложение предлагает быстрый вход
(PIN хранится на устройстве, см. `docs/fast-login/`). Пароль снова нужен после
переустановки, сброса пароля на другом устройстве (refresh отозван) или 30 дней
без входа.

## Как проверить
1. Новый номер → код в WhatsApp → пароль `yoko2026a` → имя → вход.
2. Выход → тот же номер → «Пароль» → вход без кода.
3. 5 неверных паролей → «Слишком много попыток, попробуйте через 15 минут»,
   «Войти по коду» работает.
4. «Забыли пароль?» → код → новый пароль → на втором устройстве сессия
   завершилась.
5. 4 запроса кода подряд → паузы 1 / 2 / 5 минут, затем «попробуйте через час».
