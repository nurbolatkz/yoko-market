# Design Tokens — YokoMarket
*Source: `lib/theme/app_theme.dart` — verified 2026-11-09*

## Colors — `AppColors` (YO market, 2026-12)

The old purple / lavender / navy / yellow palette was **removed** from the
code. Use only these tokens:

| Token | Hex | Semantic use |
|---|---|---|
| `peachTop` | `#FBE1CE` | Top of the warm Home gradient |
| `peachBottom` | `#FEF7F5` | Page / scaffold / app bar background |
| `peachSoft` | `#FCE9DF` | Icon tiles, chips, secondary button, soft cards |
| `surface` | `#FFFFFF` | Cards, grouped lists, sheets |
| `ink` | `#2B2A30` | Primary text |
| `navyMuted` | `#66637A` | Secondary / hint / caption text |
| `border` | `#EEECF3` | Dividers, disabled button background |
| `brandRed` | `#E3222F` | Accent: selection, focus, links, badges, active tab |
| `brandOrange` | `#F25A1D` | Gradient start, icons, progress indicators |
| `brandAmber` / `brandYellow` | `#FCAF03` / `#FFD425` | Coins, swoosh, small highlights |
| `brandMagenta` | `#CC0966` | End of `AppGradients.level` |
| `success` / `successSoft` | `#23804A` / `#EAF7EF` | Delivered, accruals, in stock |
| `error` / `errorSoft` | `#D92D2D` / `#FFF0F0` | Errors, destructive actions, cancelled |
| `warn` / `warnSoft` | `#B45309` / `#FEF3C7` | Warnings, out of stock, pending payment, demo notices |

Gradients (`AppGradients`): `brand` (orange → red) — primary buttons only;
`loyalty` (peach → pale pink) — light loyalty / balance surfaces with dark
text; `level` (red → magenta) — hero cards with white text; `homeBackground`.

**Rule:** never hardcode hex in widget files. Use `AppColors.*` tokens only.

## Typography — `NunitoSans`

Font family: **`NunitoSans`** (set globally in `AppTheme`). Never override `fontFamily` inside a widget.
Covers: Russian, Kazakh, `₸` symbol.

| Role | `textTheme` key | Weight | Size |
|---|---|---|---|
| Screen / AppBar title | `headlineSmall` | w700 | ~24 |
| Section header | `titleLarge` | w700 | 16 (overridden) |
| Card title / price | `titleMedium` | w600 | ~16 |
| Sub-label | `titleSmall` | w600 | ~14 |
| Body copy | `bodyMedium` | w400 | ~14 |
| Caption / hint | `bodySmall` | w400 | 13 |
| Button label | `labelLarge` | w700 | ~14 |

AppBar title style: `NunitoSans, 24px, w800` (overridden in `AppBarTheme`).

**All text inside a `Row` must be wrapped in `Flexible`, `Expanded`, or `ConstrainedBox(maxWidth:…)` — never unbounded.**
Do not disable text scaling (`textScaleFactor`) to match a mockup.

## Spacing — `AppSpacing`

| Token | dp | Typical use |
|---|---|---|
| `xs` | 4 | Tight inline gaps (icon–label) |
| `sm` | 8 | Small gaps between related elements |
| `md` | 12 | Inner card padding, compact sections |
| `lg` | 16 | Standard horizontal page margin, section padding |
| `xl` | 20 | Between content sections |
| `x2l` | 24 | Between major screen sections |
| `x3l` | 32 | Large vertical breathing room |
| `screenH` | 20 | Horizontal screen padding (`screenPadding` EdgeInsets) |

## Border Radii — `AppRadii`

| Token | dp | Use |
|---|---|---|
| `card` | 20 | Product cards, image containers |
| `button` | 14 | All buttons |
| `input` | 14 | TextFields |
| `chip` | 20 | Chips, badges |
| `image` | 16 | Standalone image containers, category tiles |

Pre-built `BorderRadius` constants: `cardBorder`, `buttonBorder`, `inputBorder`, `chipBorder`, `imageBorder`.

## Motion

- Short, interruptible: ≤ 300 ms for state transitions; ≤ 400 ms for screen-level.
- Respect `MediaQuery.disableAnimations` — skip or snap non-essential animations.
- Skeletons: 1 200 ms opacity pulse (see `Skeleton` widget).
- Intro animation: 2 800 ms (first-launch only), skippable via tap.
- Do not declare a UI "fast" without profile/release measurements.
