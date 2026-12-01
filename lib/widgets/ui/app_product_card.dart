import 'package:flutter/material.dart';

import '../../models/product.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../product_image.dart';

/// Product card of the YO market design (client mockup «Популярные
/// товары»): white card, photo on white, heart, name, package, price and the
/// gradient cart button. Out of stock: dimmed photo with a «Нет в наличии»
/// chip on it, no grey disabled button.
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
  });

  final Product product;
  final int cartQty;
  final bool isFavorite;
  final VoidCallback onTap;
  final VoidCallback onFavorite;
  final VoidCallback? onAdd;
  final VoidCallback onDecrement;
  final VoidCallback? onIncrement;
  final String imageKeyPrefix;

  @override
  Widget build(BuildContext context) {
    final canAdd = onAdd != null;
    final soldOut = !product.inStock;
    final hasDiscount =
        product.originalPrice != null && product.originalPrice! > product.price;
    final discPct = hasDiscount
        ? ((1 - product.price / product.originalPrice!) * 100).round()
        : 0;

    return InkWell(
      borderRadius: AppRadii.cardBorder,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppRadii.cardBorder,
          boxShadow: [
            BoxShadow(
              color: AppColors.brandOrange.withValues(alpha: 0.08),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Photo + badges ────────────────────────────────────────
            Expanded(
              flex: 5,
              child: Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      width: double.infinity,
                      child: Opacity(
                        opacity: soldOut ? 0.55 : 1,
                        // Photos have their own white background — no
                        // tinted box around them (mockup).
                        child: ProductImage(
                          key: Key(
                            '$imageKeyPrefix-product-image-${product.id}',
                          ),
                          imageUrl: product.imageUrl,
                          background: AppColors.surface,
                          padding: const EdgeInsets.all(4),
                        ),
                      ),
                    ),
                  ),
                  if (soldOut)
                    const Positioned(
                      left: 4,
                      right: 4,
                      bottom: 4,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        // Shrinks at large text sizes instead of being cut.
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: _SoldOutLabel(),
                        ),
                      ),
                    ),
                  if (hasDiscount)
                    Positioned(
                      top: 6,
                      left: 6,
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
                          '-$discPct%',
                          style: const TextStyle(
                            color: AppColors.surface,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    top: 0,
                    right: 0,
                    child: Semantics(
                      button: true,
                      label: isFavorite
                          ? 'Убрать из избранного'
                          : 'В избранное',
                      child: GestureDetector(
                        onTap: onFavorite,
                        behavior: HitTestBehavior.opaque,
                        child: SizedBox(
                          width: 40,
                          height: 40,
                          child: Icon(
                            isFavorite
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            size: 22,
                            color: isFavorite
                                ? AppColors.brandRed
                                : AppColors.ink,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            // ── Name ───────────────────────────────────────────────────
            Text(
              product.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.ink,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                height: 1.25,
              ),
            ),
            // ── Packaging ──────────────────────────────────────────────
            if (product.packageInfo.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                product.packageInfo,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.navyMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const Spacer(),
            // ── Price + Add / Stepper ──────────────────────────────────
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (hasDiscount)
                        Text(
                          formatMoney(product.originalPrice!.round()),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.navyMuted,
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          formatMoney(product.price.round()),
                          maxLines: 1,
                          style: TextStyle(
                            color: hasDiscount
                                ? AppColors.brandRed
                                : AppColors.ink,
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                soldOut
                    ? const SizedBox.shrink()
                    : cartQty > 0
                    ? _CardStepper(
                        qty: cartQty,
                        canIncrement: onIncrement != null,
                        onDecrement: onDecrement,
                        onIncrement: onIncrement,
                      )
                    : _CardAddButton(
                        key: Key('add-${product.id}'),
                        canAdd: canAdd,
                        onTap: onAdd,
                      ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ── Out of stock ───────────────────────────────────────────────────────────────

class _SoldOutLabel extends StatelessWidget {
  const _SoldOutLabel();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: const BoxDecoration(
        color: AppColors.peachSoft,
        borderRadius: BorderRadius.all(Radius.circular(10)),
      ),
      child: const Text(
        'Нет в наличии',
        maxLines: 1,
        style: TextStyle(
          color: AppColors.navyMuted,
          fontSize: 11,
          fontWeight: FontWeight.w700,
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
            child: Text(
              '$qty',
              textAlign: TextAlign.center,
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
  const _CardAddButton({super.key, required this.canAdd, this.onTap});

  final bool canAdd;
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
        widget.onTap?.call();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: (_pressed && widget.canAdd) ? 0.86 : 1.0,
        duration: const Duration(milliseconds: 90),
        curve: Curves.easeInOut,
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
