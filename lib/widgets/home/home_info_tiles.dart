import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../ui/app_illustration.dart';

/// «Полезное» on Home: equal tiles in a 2-column grid — «Бонусы за покупку»,
/// «Бесплатная доставка», and when available «Подарочный сертификат» and
/// «Розыгрыш». One full-width column at large text sizes; an odd last tile
/// takes the full width.
///
/// Numbers are shown only when confirmed by the backend; otherwise the
/// value line falls back to neutral text — nothing from the mockup is
/// hardcoded.
class HomeInfoTiles extends StatelessWidget {
  const HomeInfoTiles({
    super.key,
    required this.maxCashbackPercent,
    required this.freeDeliveryFrom,
    required this.onBonusTap,
    required this.onDeliveryTap,
    this.onGiftTap,
    this.raffle,
  });

  /// Programme maximum (highest tier) from `/loyalty/rules`; null → no number.
  final int? maxCashbackPercent;

  /// Confirmed free-delivery threshold; null → no number.
  final int? freeDeliveryFrom;
  final VoidCallback onBonusTap;
  final VoidCallback onDeliveryTap;

  /// «Подарочный сертификат»; null hides the tile (gift cards not available).
  final VoidCallback? onGiftTap;

  /// Active giveaway from the banners (`promo_type: giveaway`); null hides
  /// the tile.
  final HomeRaffleTile? raffle;

  static const bonusAsset = 'assets/images/home/info_bonus_coupon.webp';
  static const deliveryAsset = 'assets/images/home/info_delivery_van.webp';

  @override
  Widget build(BuildContext context) {
    final pct = maxCashbackPercent;
    final from = freeDeliveryFrom;
    final r = raffle;
    final tiles = <Widget>[
      _InfoTile(
        key: const Key('home-info-bonus'),
        title: 'Бонусы за покупку',
        value: pct != null && pct > 0 ? 'Кэшбэк до $pct%' : 'Кэшбэк YoCoin',
        accentValue: true,
        art: const _AssetArt(bonusAsset),
        onTap: onBonusTap,
      ),
      _InfoTile(
        key: const Key('home-info-delivery'),
        title: 'Бесплатная доставка',
        value: from != null && from > 0
            ? 'от ${formatMoney(from).replaceAll(' ', ' ')}'
            : 'Условия доставки',
        art: const _AssetArt(deliveryAsset),
        onTap: onDeliveryTap,
      ),
      if (onGiftTap != null)
        _InfoTile(
          key: const Key('home-info-gift'),
          title: 'Подарочный сертификат',
          value: 'Подарите близким',
          art: const _SlotArt(
            Illustrations.tileGiftCard,
            Icons.card_giftcard_rounded,
          ),
          onTap: onGiftTap!,
        ),
      if (r != null)
        _InfoTile(
          key: const Key('home-info-raffle'),
          title: 'Розыгрыш',
          value: r.until != null ? 'до ${_day(r.until!)}' : 'Участвуйте',
          detail: r.prize,
          highlighted: true,
          art: const _SlotArt(
            Illustrations.tileGiveaway,
            Icons.emoji_events_rounded,
          ),
          onTap: r.onTap,
        ),
    ];

    final titles = [
      'Бонусы за покупку',
      'Бесплатная доставка',
      if (onGiftTap != null) 'Подарочный сертификат',
      if (r != null) 'Розыгрыш',
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final tileWidth = (constraints.maxWidth - AppSpacing.md) / 2;
        // Two columns only when the longest word of every title fits beside
        // the picture — never «Подарочн|ый»; one column otherwise (narrow
        // phones, large text).
        var longest = 0.0;
        final style = DefaultTextStyle.of(context).style
            .merge(AppType.headline);
        for (final t in titles) {
          for (final word in t.split(' ')) {
            final tp = TextPainter(
              text: TextSpan(text: word, style: style),
              textScaler: MediaQuery.textScalerOf(context),
              textDirection: Directionality.of(context),
            )..layout();
            if (tp.width > longest) longest = tp.width;
            tp.dispose();
          }
        }
        if (tileWidth < longest + _InfoTile.chrome) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < tiles.length; i++) ...[
                if (i > 0) const SizedBox(height: AppSpacing.sm),
                tiles[i],
              ],
            ],
          );
        }
        final rows = <Widget>[];
        for (var i = 0; i < tiles.length; i += 2) {
          if (rows.isNotEmpty) rows.add(const SizedBox(height: AppSpacing.md));
          rows.add(
            i + 1 < tiles.length
                ? IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: tiles[i]),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(child: tiles[i + 1]),
                      ],
                    ),
                  )
                : tiles[i],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: rows,
        );
      },
    );
  }

  static String _day(DateTime d) {
    const months = [
      'января', 'февраля', 'марта', 'апреля', 'мая', 'июня', //
      'июля', 'августа', 'сентября', 'октября', 'ноября', 'декабря',
    ];
    final l = d.toLocal();
    return '${l.day} ${months[l.month - 1]}';
  }
}

/// Data for the «Розыгрыш» tile, taken from the giveaway banner.
class HomeRaffleTile {
  const HomeRaffleTile({required this.onTap, this.until, this.prize});

  final VoidCallback onTap;

  /// `valid_until` of the banner.
  final DateTime? until;

  /// Short prize line (banner subtitle), e.g. «Приз: годовой запас
  /// подгузников».
  final String? prize;
}

class _InfoTile extends StatelessWidget {
  /// Horizontal space around the text: padding, picture, gaps, chevron.
  static const chrome = 8 + _artSize + 8 + 2 + 20 + 4;

  const _InfoTile({
    super.key,
    required this.title,
    required this.value,
    required this.art,
    required this.onTap,
    this.detail,
    this.accentValue = false,
    this.highlighted = false,
  });

  final String title;
  final String value;
  final String? detail;
  final Widget art;
  final VoidCallback onTap;

  /// Value in brand red (cashback) instead of secondary grey.
  final bool accentValue;

  /// Light loyalty gradient instead of white (the giveaway).
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: [title, value, ?detail].join('. '),
      excludeSemantics: true,
      child: Material(
        color: AppColors.surface,
        borderRadius: AppRadii.cardBorder,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Ink(
            decoration: BoxDecoration(
              color: highlighted ? null : AppColors.surface,
              gradient: highlighted ? AppGradients.loyalty : null,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 76),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 10, 4, 10),
                child: Row(
                  children: [
                    // Picture first (mockup), secondary to the text.
                    art,
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(title, style: AppType.headline),
                          const SizedBox(height: 2),
                          Text(
                            value,
                            style: AppType.footnote.copyWith(
                              color: accentValue
                                  ? AppColors.brandRed
                                  : AppColors.navyMuted,
                              fontWeight: accentValue
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                          if (detail != null && detail!.isNotEmpty)
                            Text(
                              detail!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppType.footnote.copyWith(
                                color: AppColors.navyMuted,
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: AppColors.navyMuted,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The client's illustration (bonus, delivery).
class _AssetArt extends StatelessWidget {
  const _AssetArt(this.asset);
  final String asset;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      asset,
      width: _artSize,
      height: _artSize,
      fit: BoxFit.contain,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => const SizedBox(width: _artSize),
    );
  }
}

/// The designer's tile picture once its file is in `assets/illustrations/`,
/// until then [_IconArt].
class _SlotArt extends StatelessWidget {
  const _SlotArt(this.name, this.icon);
  final String name;
  final IconData icon;

  @override
  Widget build(BuildContext context) => AppIllustration(
    name,
    width: _artSize,
    height: _artSize,
    fallback: _IconArt(icon),
  );
}

/// Icon in a brand-gradient circle — the stand-in for a missing picture.
class _IconArt extends StatelessWidget {
  const _IconArt(this.icon);
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: _artSize,
      height: _artSize,
      decoration: const BoxDecoration(
        gradient: AppGradients.brand,
        shape: BoxShape.circle,
      ),
      child: Icon(icon, color: AppColors.brandYellow, size: 20),
    );
  }
}

/// Picture size in a tile (mockup: ~36 pt).
const double _artSize = 36;
