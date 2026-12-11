# Страница приглашения `/invite/<код>` — готовый шаблон

Заменяет текущую страницу (`config/urls.py › _invite_landing`, фиолетовая «Yoko Market»).
Цель — посетитель сразу видит, **кто пригласил, сколько он получит и какую кнопку нажать**.

Дизайн (11.12, по замечаниям заказчика):
- шрифт **Manrope** (кириллица), веса 400 / 500 / 600 / 700 / 800 — жирно только заголовок,
  сумма бонуса и кнопка;
- цвета: `#F52238` основной, `#FF711C` акцент, фон hero `#FFF2E9`, фон страницы `#FAF9F7`,
  текст `#222126` / `#777480`; градиент — только у кнопки установки;
- отступы по сетке 8 pt; радиусы: карточки 24, кнопки 16;
- купон с монетой YoCoin, кодом и «Копировать» → «Код скопирован ✓»;
- кнопка под платформу посетителя (iOS / Android), вторая — ссылкой;
- шаги с иконками 01–03, блок «Выгодно вам и вашим друзьям»;
- нажатие на кнопку магазина **тоже копирует код** — после входа его остаётся вставить
  (без SDK это максимум автоматического переноса; на Android дополнительно `referrer=` в
  ссылке Google Play);
- появление один раз, коротко, выключается при «Уменьшить движение»; без конфетти.

Файлы:
- `invite.html` — Django-шаблон (положить в `templates/landing/invite.html`);
- `yo-market-logo.png` — логотип (в `static/landing/`).

## Контекст шаблона

| Переменная | Пример | Откуда |
|---|---|---|
| `code` | `RQKYRG` | из URL, `upper()` |
| `valid` | `True` | код есть в базе (`User.referral_code`) |
| `referrer_name` | `Асель` | **только имя** пригласившего (первое слово `full_name`), иначе `None` |
| `bonus_user` | `1 000` | `referral_bonus_user`, с пробелом-разделителем тысяч |
| `bonus_referrer` | `300` | `referral_bonus_referrer` |
| `platform` | `ios` / `android` / `other` | User-Agent |
| `app_store_id` | `6821621916` | env `IOS_APP_STORE_ID` |
| `app_store_url` | `https://apps.apple.com/app/id6821621916` | |
| `play_store_url` | `https://play.google.com/store/apps/details?id=kz.yokosun.yokomarket&referrer=invite_code%3DRQKYRG` | env `ANDROID_PACKAGE` (не `IOS_BUNDLE_ID`) |
| `logo_url` | `https://app.yoko-sun.kz/static/landing/yo-market-logo.png` | абсолютный — нужен для превью в WhatsApp/Telegram |
| `privacy_url` | `https://yoko-sun.kz/privacy-policy` | настройка `privacy_url` |

```python
from django.shortcuts import render

def _invite_landing(request, code):
    code = code.strip().upper()[:20]
    referrer = User.objects.filter(referral_code=code).first()
    ua = request.META.get('HTTP_USER_AGENT', '').lower()
    platform = 'ios' if ('iphone' in ua or 'ipad' in ua) else 'android' if 'android' in ua else 'other'
    name = (referrer.full_name or '').split()[0] if referrer and referrer.full_name else None
    return render(request, 'landing/invite.html', {
        'code': code,
        'valid': referrer is not None,
        'referrer_name': name,
        'bonus_user': f'{_get_bonus_user():,}'.replace(',', ' '),
        'bonus_referrer': f'{_get_bonus_referrer():,}'.replace(',', ' '),
        'platform': platform,
        ...
    })
```

Неизвестный код → та же страница с `valid=False` («Эта ссылка больше не действует»), статус 200.

## Тексты — честные

Без стороннего SDK код **не переживает установку из магазина**, поэтому страница не обещает
«применится автоматически». Она говорит: вставьте код в «Есть код приглашения?», а если после
установки снова открыть ссылку — код подставится сам (это правда: ссылка тогда открывает
приложение).
