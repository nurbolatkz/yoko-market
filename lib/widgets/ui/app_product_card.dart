import 'package:flutter/material.dart';

import '../../models/product.dart';
import '../../models/product_attributes.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';

import 'package:flutter/services.dart';

import '../product_image.dart';
import 'motion.dart';
import 'cart_flight.dart';

/// Product card of the YO market design, refined after the 2026-12 review:
///
/// 1. **Photo** in a fixed 1.1 : 1 area on white, full strength (no faint
///    out-of-stock photos), heart top-right (44 pt), discount badge.
/// 2. **Price** directly under the photo — so prices line up across a row —
///    with the gradient cart button or the stepper beside it.
/// 3. **Name** (2 lines).
/// 4. **Meta line** from real product data: size, and «Нет в наличии» when
///    the product is out of stock (instead of a disabled button).
///
/// [heightFor] gives the height the content needs at a given width and text
/// size; Home rows and the Catalog grid use it, so nothing overflows.
///
/// [imageKeyPrefix] must be set by the caller ('home' or 'catalog') so
/// integration tests can locate the ProductImage by screen.
class AppProductCard extends StatelessWidget {
  const AppProductCard({
    super.key,
    required this.product,
    required this.cartQty,
    required this.isFavorite,
    required this.onTap,
    required this.onFavorite,
    this.onAdd,
    required this.onDecrement,
    this.onIncrement,
    required this.imageKeyPrefix,
    this.compact = false,
    this.heroTag,
  });

  /// Shared with [ProductDetailScreen] so the photo flies into the detail
  /// page. Must be unique among the cards on screen.
  final Object? heroTag;

  final Product product;
  final int cartQty;
  final bool isFavorite;
  final VoidCallback onTap;
  final VoidCallback onFavorite;
  final VoidCallback? onAdd;
  final VoidCallback onDecrement;
  final VoidCallback? onIncrement;
  final String imageKeyPrefix;

  /// Horizontal layout — photo on the left, name and price on the right
  /// («Недавно просмотренные»). Same actions as the regular card.
  final bool compact;

  static const _padding = 10.0;
  static const _compactPhoto = 64.0;

  /// Height of a [compact] card at the current text size.
  static double compactHeightFor(BuildContext context) {
    final t = MediaQuery.textScalerOf(context);
    final nameLines = t.scale(_nameSize) * 1.25 * 2;
    // The name row is at least as tall as the heart's 34 pt tap area.
    final name = nameLines > 34 ? nameLines : 34.0;
    final price = t.scale(16) * 1.2;
    final right = name + 4 + (price > 36 ? price : 36.0);
    return 2 * _padding + (right > _compactPhoto ? right : _compactPhoto);
  }

  static const _photoAspect = 1.1;
  static const _priceSize = 18.0;
  static const _nameSize = 13.5;
  static const _metaSize = 12.5;
  static const _metaStyle = TextStyle(
    color: AppColors.navyMuted,
    fontSize: _metaSize,
    height: 1.3,
    fontWeight: FontWeight.w500,
  );

  /// Height of a card of [width] at the current text size.
  static double heightFor(BuildContext context, double width) {
    final t = MediaQuery.textScalerOf(context);
    final photo = (width - 2 * _padding) / _photoAspect;
    final price = t.scale(_priceSize) * 1.2;
    final priceRow = price > 36 ? price : 36.0;
    final name = t.scale(_nameSize) * 1.25 * 2;
    // Two meta lines: size, then stock — never «Нет в на…».
    final meta = t.scale(_metaSize) * 1.3 * 2;
    return 2 * _padding + photo + 8 + priceRow + 4 + name + 2 + meta + 4;
  }

  @override
  Widget build(BuildContext context) {
    if (compact) return _compact(context);
    final canAdd = onAdd != null;
    final soldOut = !product.inStock;
    final hasDiscount =
        product.originalPrice != null && product.originalPrice! > product.price;
    final discPct = hasDiscount
        ? ((1 - product.price / product.originalPrice!) * 100).round()
        : 0;
    // Real attributes only: «Размер L · 9–13 кг» for diapers, «100 шт.» /
    // «5 л» for household goods — never «Размер M» on dishwasher tablets.
    final sizeText = ProductAttributes.of(product).join(' · ');
    final meta = [sizeText, if (soldOut) 'Нет в наличии'].join('\n').trim();

    return PressFeedback(
      scale: 0.98,
      child: InkWell(
        borderRadius: AppRadii.cardBorder,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(_padding),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppRadii.cardBorder,
            boxShadow: [
              BoxShadow(
                color: AppColors.brandOrange.withValues(alpha: 0.06),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Photo + badges ────────────────────────────────────────
              AspectRatio(
                aspectRatio: _photoAspect,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        // Photos have their own white background — no tinted
                        // box, no border, no fading.
                        child: _hero(
                          ProductImage(
                            key: Key(
                              '$imageKeyPrefix-product-image-${product.id}',
                            ),
                            imageUrl: product.imageUrl,
                            background: AppColors.surface,
                            padding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                    ),
                    if (hasDiscount)
                      Positioned(
                        top: 4,
                        left: 4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: const BoxDecoration(
                            gradient: AppGradients.brand,
                            borderRadius: BorderRadius.all(Radius.circular(8)),
                          ),
                          child: Text(
                            '−$discPct %',
                            style: const TextStyle(
                              color: AppColors.surface,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      top: -4,
                      right: -4,
                      child: Semantics(
                        button: true,
                        label: isFavorite
                            ? 'Убрать из избранного'
                            : 'В избранное',
                        excludeSemantics: true,
                        child: GestureDetector(
                          onTap: onFavorite,
                          behavior: HitTestBehavior.opaque,
                          child: SizedBox(
                            width: AppSpacing.minTouch,
                            height: AppSpacing.minTouch,
                            child: Center(
                              child: FavoriteHeart(isFavorite: isFavorite),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              // ── Price + Add / Stepper (same height on every card) ─────
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 36),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: formatMoney(product.price.round()),
                                style: TextStyle(
                                  color: hasDiscount
                                      ? AppColors.brandRed
                                      : AppColors.ink,
                                  fontSize: _priceSize,
                                  // Fixed line height: ₸ comes from the
                                  // fallback font, whose line box is taller.
                                  height: 1.2,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (hasDiscount)
                                TextSpan(
                                  text:
                                      '  ${formatMoney(product.originalPrice!.round())}',
                                  style: const TextStyle(
                                    color: AppColors.navyMuted,
                                    fontSize: 12,
                                    height: 1.2,
                                    decoration: TextDecoration.lineThrough,
                                  ),
                                ),
                            ],
                          ),
                          maxLines: 1,
                        ),
                      ),
                    ),
                    if (!soldOut) ...[
                      const SizedBox(width: 6),
                      cartQty > 0
                          ? _CardStepper(
                              qty: cartQty,
                              canIncrement: onIncrement != null,
                              onDecrement: onDecrement,
                              onIncrement: onIncrement,
                            )
                          : _CardAddButton(
                              key: Key('add-${product.id}'),
                              imageUrl: product.imageUrl,
                              canAdd: canAdd,
                              onTap: onAdd,
                            ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 4),
              // ── Name ───────────────────────────────────────────────────
              Text(
                product.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.ink,
                  fontSize: _nameSize,
                  fontWeight: FontWeight.w500,
                  height: 1.25,
                ),
              ),
              // ── Size · stock (real data only) ──────────────────────────
              if (meta.isNotEmpty) ...[
                const SizedBox(height: 2),
                // Stock status keeps its own line, so long attributes can
                // never push «Нет в наличии» out of the card.
                Semantics(
                  key: Key('$imageKeyPrefix-meta-${product.id}'),
                  label: meta.replaceAll('\n', ', '),
                  excludeSemantics: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (sizeText.isNotEmpty)
                        Text(
                          sizeText,
                          maxLines: soldOut ? 1 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: _metaStyle,
                        ),
                      if (soldOut)
                        Text(
                          'Нет в наличии',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _metaStyle.copyWith(color: AppColors.warn),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _hero(Widget photo) {
    final tag = heroTag;
    return tag == null ? photo : Hero(tag: tag, child: photo);
  }

  Widget _compact(BuildContext context) {
    final soldOut = !product.inStock;
    final canAdd = onAdd != null;
    final hasDiscount =
        product.originalPrice != null && product.originalPrice! > product.price;
    return Semantics(
      container: true,
      child: PressFeedback(
        scale: 0.98,
        child: InkWell(
          borderRadius: AppRadii.cardBorder,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(_padding),
            decoration: const BoxDecoration(
              color: AppColors.surface,
              borderRadius: AppRadii.cardBorder,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: _compactPhoto,
                    height: _compactPhoto,
                    child: _hero(
                      ProductImage(
                        key: Key('$imageKeyPrefix-product-image-${product.id}'),
                        imageUrl: product.imageUrl,
                        background: AppColors.surface,
                        padding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              product.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.ink,
                                fontSize: _nameSize,
                                fontWeight: FontWeight.w500,
                                height: 1.25,
                              ),
                            ),
                          ),
                          Semantics(
                            button: true,
                            label: isFavorite
                                ? 'Убрать из избранного'
                                : 'В избранное',
                            excludeSemantics: true,
                            child: GestureDetector(
                              onTap: onFavorite,
                              behavior: HitTestBehavior.opaque,
                              // 44 pt target; the icon sits in its corner.
                              child: SizedBox(
                                width: AppSpacing.minTouch,
                                height: 34,
                                child: Align(
                                  alignment: Alignment.topRight,
                                  child: FavoriteHeart(
                                    isFavorite: isFavorite,
                                    size: 20,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 36),
                        child: Row(
                          children: [
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  formatMoney(product.price.round()),
                                  maxLines: 1,
                                  style: TextStyle(
                                    color: hasDiscount
                                        ? AppColors.brandRed
                                        : AppColors.ink,
                                    fontSize: 16,
                                    height: 1.2,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            if (soldOut)
                              Text(
                                'Нет в наличии',
                                style: _metaStyle.copyWith(
                                  color: AppColors.warn,
                                ),
                              )
                            else if (cartQty > 0)
                              _CardStepper(
                                qty: cartQty,
                                canIncrement: onIncrement != null,
                                onDecrement: onDecrement,
                                onIncrement: onIncrement,
                              )
                            else
                              _CardAddButton(
                                key: Key('add-compact-${product.id}'),
                                imageUrl: product.imageUrl,
                                canAdd: canAdd,
                                onTap: onAdd,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Stepper ────────────────────────────────────────────────────────────────────

class _CardStepper extends StatelessWidget {
  const _CardStepper({
    required this.qty,
    required this.canIncrement,
    required this.onDecrement,
    this.onIncrement,
  });

  final int qty;
  final bool canIncrement;
  final VoidCallback onDecrement;
  final VoidCallback? onIncrement;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 32,
      decoration: BoxDecoration(
        color: AppColors.peachSoft,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _CardStepBtn(icon: Icons.remove, onTap: onDecrement, active: true),
          SizedBox(
            width: 26,
            child: RollingNumber(
              value: qty,
              style: const TextStyle(
                color: AppColors.brandRed,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          _CardStepBtn(
            icon: Icons.add,
            onTap: onIncrement,
            active: canIncrement,
          ),
        ],
      ),
    );
  }
}

class _CardStepBtn extends StatelessWidget {
  const _CardStepBtn({
    required this.icon,
    required this.onTap,
    required this.active,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: active ? onTap : null,
      child: SizedBox(
        width: 32,
        height: 32,
        child: Icon(
          icon,
          size: 16,
          color: active ? AppColors.brandRed : AppColors.border,
        ),
      ),
    );
  }
}

// ── Add button (with spring press animation) ───────────────────────────────────

class _CardAddButton extends StatefulWidget {
  const _CardAddButton({
    super.key,
    required this.canAdd,
    required this.imageUrl,
    this.onTap,
  });

  final bool canAdd;
  final String imageUrl;
  final VoidCallback? onTap;

  @override
  State<_CardAddButton> createState() => _CardAddButtonState();
}

class _CardAddButtonState extends State<_CardAddButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        if (widget.onTap != null) {
          HapticFeedback.lightImpact();
          CartFlight.launch(context, imageUrl: widget.imageUrl);
          widget.onTap!();
        }
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: (_pressed && widget.canAdd && !Motion.reduced(context))
            ? 0.86
            : 1.0,
        duration: _pressed ? Motion.press : Motion.release,
        curve: _pressed ? Curves.easeOut : Motion.spring,
        child: Semantics(
          button: true,
          enabled: widget.canAdd,
          label: 'В корзину',
          child: Container(
            width: 44,
            height: 36,
            decoration: BoxDecoration(
              gradient: widget.canAdd ? AppGradients.brand : null,
              color: widget.canAdd ? null : AppColors.border,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.shopping_cart_outlined,
              size: 20,
              color: widget.canAdd ? AppColors.surface : AppColors.navyMuted,
            ),
          ),
        ),
      ),
    );
  }
}
