# Component Rules — YokoMarket
*Source: `lib/widgets/ui/`, `lib/screens/` — verified 2026-11-09*

## State contract (applies to every async component)

| State | Requirement |
|---|---|
| **loading** | `Skeleton` widget; no layout jump vs loaded state |
| **empty** | Centred icon (48 dp, `navyMuted`) + `bodyMedium` text + optional retry button |
| **error** | `bodySmall navyMuted` message + `TextButton('Повторить')` |
| **disabled** | `onPressed: null` — Flutter auto-dims; never fake-disable with color overrides |
| **success** | Immediate transition or green (`AppColors.success`) indicator |

---

## Header / AppBar

- Background: `AppColors.background`; elevation 0; `centerTitle: false`.
- Left: `YoMarketLogo` — the client's horizontal «YO market» logo **as delivered** (transparent PNG): `assets/images/brand/yo_market_logo_line.png`. The square version `yo_market_logo.png` is for icon / splash only. Use the image only — never redraw it, re-arrange it, or change its letters, spacing, size ratios or weights in code; never on product cards or banners.
- City selector: `ConstrainedBox(maxWidth: 50)` + `overflow: ellipsis` for long names.
- Home header (YO market redesign): `YoMarketLogo` + pill search field below it. Submitting search opens the Catalog tab.
- AppBar / `SubpageHeader` title: `AppType.title2` (system font, 20 pt w700, `AppColors.ink`).

## Search field

- Catalog tab only. Home tab must not have an inline search `TextField`.
- State: idle border `AppColors.border`; focused border `AppColors.brandRed (1.5 dp)`.
- Error: `AppColors.error` border + inline `bodySmall` message.

## Banner carousel (Home hero — YO market)

Widget: `HomeHeroCarousel` (`lib/widgets/home/home_hero_banner.dart`).

- Hidden when there are no published hero banners — no placeholder, no height reservation.
- Proportions 2.4:1 (`kHeroBannerAspect`, backend banners are 1942×809). Radius `AppRadii.card`.
- **Two image formats** (`BannerItem.imageKind`):
  - `ready` (default, all current backend banners): text is baked into the image → `BoxFit.contain`, **no Flutter text on top**, never cropped.
  - `illustration`: image without text → Flutter draws title/subtitle in the free left area (faces stay on the right), CTA **only** when `action_type` is `category`/`product` with a value. Height grows with text scale.
- No image → compact text card (~96 dp), never a large empty fill. Image error → same compact fallback.
- Loading → `HomeHeroSkeleton` with the final proportions.
- Tap: illustration with action → its category/product; otherwise → `PromotionDetailScreen(bannerId)`.
- Dots: `AppColors.brandRed` active, `AppColors.peachTop` inactive.

## Category tile

- 4 tiles per row; max 8 displayed (4 × 2). Order from backend `set_home` field.
- Shape: `ClipRRect(BorderRadius.circular(AppRadii.image))` over a fixed square.
- Background: `AppColors.peachBottom` when no image.
- Image: `Image.network`, `BoxFit.cover`; fallback `Icons.category_outlined, AppColors.navyMuted`.
- Label: `bodySmall`, `textAlign: center`, `maxLines: 2`, `overflow: ellipsis`.
- Tap: `onCategorySelected(category.name)` → switch to Catalog tab pre-filtered.
- At `textScaleFactor` > 1.3: allow label to wrap without clipping the tile.
- States: loading → `Skeleton.rect(height: tile_size, radius: AppRadii.image)`.

## Product card

YO market design (client mockup «Популярные товары», 2026-11) — `AppProductCard`:
1. **Photo** on white (`ProductImage(background: AppColors.surface)`) — no tinted box; heart top-right; discount badge top-left.
2. **Name** — 13.5 / w700, ink, `maxLines: 2`.
3. **Package / size** — 12 / w600, navyMuted.
4. **Price** (18 / w900, ink; brandRed + struck-through old price on sale) **+ gradient cart button** (`AppGradients.brand`, white icon); in the cart → peach stepper.

Out of stock: photo at 0.55 opacity, «Нет в наличии» chip on the photo, **no** cart button (never a grey disabled one).
Home shows products only in short horizontal rows (≤ 8 cards) + «Смотреть все товары»; the full list is the Catalog tab.

## Price display

- Regular: `AppColors.ink`.
- Promo: promo price `AppColors.brandRed` + original `bodySmall, navyMuted, TextDecoration.lineThrough`.
- Currency symbol: `₸` — always after the number (`1 490 ₸`).
- Do not invent discounts or promo prices not present in API data.

## Stock / availability

- In stock: `AppColors.success` dot or text "В наличии".
- Low stock: `AppColors.warn` indicator (threshold defined by backend).
- Out of stock: `AppColors.navyMuted`, button disabled.
- Do not display stock numbers not provided by the API.

## Quantity stepper

- Min size per cell: 48 × 48 dp.
- States: at min → decrement button disabled; at stock limit → increment disabled.
- Loading: show `CircularProgressIndicator(strokeWidth: 2, color: AppColors.brandOrange)` in place of value.

## Cart (bottom nav badge)

- Badge: `Badge(label: Text('$count'))` on Cart nav item, `AppColors.brandRed` bg / white text.
- No floating cart panel over Home content — cart count visible via nav badge only.

## CTA buttons

| Variant | Widget | Use |
|---|---|---|
| Primary | `FilledButton` / `AppButton(variant: .primary)` | Add to cart, confirm, pay |
| Secondary | `AppButton(variant: .secondary)` | Secondary actions (peachSoft bg, brandRed text) |
| Outlined | `OutlinedButton` | Cancel, back-to-catalog |
| Text | `TextButton` | Destructive / tertiary (navyMuted) |

Loading inside button: `SizedBox(18,18)` → `CircularProgressIndicator(strokeWidth: 2, color: white)`.
Minimum height: 52 dp (set in `AppTheme`).

## Tabs (NavigationBar)

5 tabs in fixed order: **Главная · Каталог · Избранное · Корзина · Профиль** (`YoBottomNav`: floating white bar, brand-gradient pill on the active tab).
Height: 72 dp. Do not reorder or rename without explicit agreement.
Selected icon: filled/rounded variant. Unselected: outlined variant.

## Forms and OTP

- `TextField` uses `InputDecorationTheme` from `AppTheme` — never override border or fill manually.
- Focused border: `AppColors.brandRed, 1.5 dp`. Error border: `AppColors.error`.
- OTP / PIN cells: 48 × 48 dp minimum; white when empty, `AppColors.brandRed` border when active; cells shrink to fit 320 pt.
- Error: `AppColors.error` border + `bodySmall` inline message below the field — not a snackbar for field-level errors.
- Success: immediate navigation; no artificial delay.
- Keyboard: use `keyboardType` and `textInputAction` to give users the right keyboard.

## Skeleton

Use `Skeleton` widget from `lib/widgets/ui/skeleton.dart`:
- `Skeleton.rect(width: ..., height: ..., radius: ...)` — rectangular areas.
- `Skeleton.circle(size: ...)` — avatars, icons.
- Background: `AppColors.peachSoft`; 1 200 ms pulse animation.
- Skeletons must match the loaded layout dimensions to avoid reflow.

## EmptyState

Use `EmptyState` widget from `lib/widgets/ui/empty_state.dart`.
- `icon`: centred, 48 dp, `AppColors.navyMuted`.
- `headline`: `NunitoSans, 22 px, w800`.
- `body`: `bodyMedium / bodySmall, navyMuted`.
- Optional `AppButton` action.

---

## Promotion detail screen

| Element | Rule |
|---|---|
| AppBar title | `giveaway` → "Розыгрыш"; default → "Подборка" |
| Hero image | `BoxFit.fitWidth`, `width: double.infinity` — full image, no cropping |
| Ended banner | `AppColors.warnSoft` bg + `AppColors.warn` text (use tokens, not hardcoded hex) |
| Sections | Render from `sections` JSON; `full_description` text as plain fallback |
| CTA (hasAction) | `_ActionButton` with product or catalog routing |
| CTA (no action) | `_CatalogButton` — "Смотреть товары", same `FilledButton` style |
| Spacing | top padding 12 dp, section gap 20 dp, button margin-top 24 dp |
| Description text | `AppColors.ink` (not `navyMuted`) — full contrast |
