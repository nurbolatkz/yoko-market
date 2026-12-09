import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/cart_item.dart';
import '../providers/auth_provider.dart';
import '../providers/market_provider.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/connected_product_card.dart';
import '../widgets/product_image.dart';
import '../widgets/ui/brand_button.dart';
import '../widgets/ui/brand_stepper.dart';
import '../widgets/ui/app_illustration.dart';
import '../widgets/ui/empty_state.dart';
import 'auth/phone_screen.dart';
import 'category_products_screen.dart' show productCardExtent;
import 'checkout_screen.dart';
import 'product_detail_screen.dart';
import '../widgets/ui/motion.dart';

/// «Корзина» in the YO market style (client mockup 18.jpg, 5th screen).
///
/// Shows only what the cart itself knows: lines, quantities and the sum of
/// shelf prices. Delivery, promo code and bonuses are calculated by
/// `POST /checkout/estimate` on the checkout screen — never here.
class CartScreen extends StatelessWidget {
  const CartScreen({super.key, this.onGoToCatalog});

  final VoidCallback? onGoToCatalog;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<MarketProvider>();
    final items = provider.cartItems;

    return Scaffold(
      backgroundColor: AppColors.peachBottom,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(
              onClear: items.isEmpty
                  ? null
                  : () => _confirmClear(context, provider),
            ),
            Expanded(
              child: items.isEmpty
                  ? _EmptyCart(onGoToCatalog: onGoToCatalog)
                  : _CartBody(items: items, provider: provider),
            ),
          ],
        ),
      ),
      bottomNavigationBar: items.isEmpty
          ? null
          : _CheckoutBar(total: provider.cartTotalAmount.round()),
    );
  }

  void _confirmClear(BuildContext context, MarketProvider provider) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Очистить корзину?'),
        content: const Text('Все товары будут удалены из корзины.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          TextButton(
            key: const Key('cart-clear-confirm'),
            style: TextButton.styleFrom(foregroundColor: AppColors.brandRed),
            onPressed: () {
              provider.clearCart();
              Navigator.pop(ctx);
            },
            child: const Text('Очистить'),
          ),
        ],
      ),
    );
  }
}

/// Centered «Корзина»; «Очистить» on the right in brand red.
class _Header extends StatelessWidget {
  const _Header({required this.onClear});

  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(16) / 16 > 1.3;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 0),
      child: SizedBox(
        height: 52,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: large ? 52 : 96),
              child: Text(
                'Корзина',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.ink,
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (onClear != null)
              Align(
                alignment: Alignment.centerRight,
                child: large
                    // No room for the word next to a large title.
                    ? IconButton(
                        key: const Key('cart-clear'),
                        tooltip: 'Очистить корзину',
                        onPressed: onClear,
                        color: AppColors.brandRed,
                        icon: const Icon(Icons.delete_sweep_outlined),
                      )
                    : TextButton(
                        key: const Key('cart-clear'),
                        onPressed: onClear,
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.brandRed,
                          minimumSize: const Size(48, 48),
                        ),
                        child: const Text(
                          'Очистить',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CartBody extends StatelessWidget {
  const _CartBody({required this.items, required this.provider});

  final List<CartItem> items;
  final MarketProvider provider;

  @override
  Widget build(BuildContext context) {
    final units = provider.cartItemCount;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      children: [
        _Card(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8, bottom: 4),
                child: Text(
                  'Товары · ${items.length}',
                  style: const TextStyle(
                    color: AppColors.brandRed,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0)
                  const Divider(
                    height: 1,
                    endIndent: 8,
                    color: AppColors.border,
                  ),
                _CartLine(item: items[i], provider: provider),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        _Card(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              _SummaryRow(
                label: 'Всего товаров',
                value: '$units ${pluralRu(units, 'штука', 'штуки', 'штук')}',
              ),
              const SizedBox(height: AppSpacing.sm),
              _SummaryRow(
                key: const Key('cart-sum'),
                label: 'Сумма',
                value: formatMoney(provider.cartTotalAmount.round()),
                strong: true,
              ),
              const SizedBox(height: AppSpacing.md),
              const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: AppColors.navyMuted,
                  ),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Доставку, промокод и бонусы посчитаем при оформлении.',
                      style: TextStyle(
                        color: AppColors.navyMuted,
                        fontSize: 13,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child, required this.padding});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadii.cardBorder,
        boxShadow: [
          BoxShadow(
            color: AppColors.brandOrange.withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// One cart line: photo · name / package / unit price · stepper + line total.
/// Swipe left to remove (with «Вернуть»); «−» at 1 also removes.
class _CartLine extends StatelessWidget {
  const _CartLine({required this.item, required this.provider});

  final CartItem item;
  final MarketProvider provider;

  void _remove(BuildContext context) {
    final product = item.product;
    final qty = item.quantity;
    provider.removeFromCart(product.id);
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: const Text('Товар удалён из корзины'),
        persist: false,
        action: SnackBarAction(
          label: 'Вернуть',
          textColor: AppColors.brandAmber,
          onPressed: () => provider.addToCartWithQty(product, qty),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = item.product;
    final atMax = item.quantity >= p.stockQuantity;

    return Dismissible(
      key: Key('cart-item-${p.id}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => _remove(context),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        color: AppColors.errorSoft,
        child: const Icon(
          Icons.delete_outline_rounded,
          color: AppColors.brandRed,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => ProductDetailScreen(product: p),
                ),
              ),
              child: ClipRRect(
                borderRadius: AppRadii.imageBorder,
                child: Container(
                  width: 76,
                  height: 76,
                  color: AppColors.peachBottom,
                  child: ProductImage(imageUrl: p.imageUrl),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(
                      p.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.ink,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                      ),
                    ),
                  ),
                  if (p.packageInfo.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      p.packageInfo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.navyMuted,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                  const SizedBox(height: 2),
                  Text(
                    item.quantity > 1
                        ? '${formatMoney(p.price.round())} / шт.'
                        : formatMoney(p.price.round()),
                    style: const TextStyle(
                      color: AppColors.navyMuted,
                      fontSize: 12.5,
                    ),
                  ),
                  _StepperAndTotal(
                    stepper: Transform.translate(
                      // Align the first circle with the text column.
                      offset: const Offset(-7, 0),
                      child: BrandStepper(
                        keyPrefix: 'cart-${p.id}',
                        value: item.quantity,
                        onDecrement: item.quantity <= 1
                            ? () => _remove(context)
                            : () => provider.updateQuantity(
                                p.id,
                                item.quantity - 1,
                              ),
                        onIncrement: atMax
                            ? null
                            : () => provider.updateQuantity(
                                p.id,
                                item.quantity + 1,
                              ),
                      ),
                    ),
                    total: CountUpText(
                      value: item.totalPrice.round(),
                      format: formatMoney,
                      fromZero: false,
                      duration: const Duration(milliseconds: 350),
                      textKey: Key('cart-line-total-${p.id}'),
                      maxLines: 1,
                      style: const TextStyle(
                        color: AppColors.ink,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (atMax)
                    Text(
                      'Больше нет в наличии',
                      key: Key('cart-max-${p.id}'),
                      style: const TextStyle(
                        color: AppColors.warn,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Stepper on the left, line total on the right; at large text sizes the
/// total moves under the stepper instead of being squeezed or clipped.
class _StepperAndTotal extends StatelessWidget {
  const _StepperAndTotal({required this.stepper, required this.total});

  final Widget stepper;
  final Widget total;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(16) / 16 > 1.3;
    final padded = Padding(
      padding: const EdgeInsets.only(right: 8),
      child: total,
    );
    if (large) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          stepper,
          Align(alignment: Alignment.centerRight, child: padded),
        ],
      );
    }
    return Row(
      children: [
        stepper,
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Align(alignment: Alignment.centerRight, child: padded),
        ),
      ],
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    super.key,
    required this.label,
    required this.value,
    this.strong = false,
  });

  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: AppColors.navyMuted, fontSize: 14.5),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Text(
          value,
          style: TextStyle(
            color: AppColors.ink,
            fontSize: strong ? 17 : 14.5,
            fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// «Итого N ₸ · [Оформить заказ]» pinned above the tab bar.
class _CheckoutBar extends StatelessWidget {
  const _CheckoutBar({required this.total});

  final int total;

  void _onCheckout(BuildContext context) {
    final auth = context.read<AuthProvider>();
    final nav = Navigator.of(context);
    if (!auth.isAuthenticated) {
      nav.push(
        MaterialPageRoute(
          builder: (_) => PhoneScreen(
            fromCheckout: true,
            // After login: PhoneScreen pops itself, CheckoutScreen is already
            // pushed on the stack → user lands directly on checkout.
            onSuccess: () => nav.push(
              MaterialPageRoute(builder: (_) => const CheckoutScreen()),
            ),
          ),
        ),
      );
      return;
    }
    nav.push(MaterialPageRoute(builder: (_) => const CheckoutScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final totalBlock = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Итого',
          style: TextStyle(color: AppColors.navyMuted, fontSize: 13),
        ),
        CountUpText(
          value: total,
          format: formatMoney,
          fromZero: false,
          duration: const Duration(milliseconds: 450),
          textKey: const Key('cart-total'),
          maxLines: 1,
          style: const TextStyle(
            color: AppColors.ink,
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
    final button = BrandButton(
      key: const Key('cart-checkout-btn'),
      label: 'Оформить заказ',
      onPressed: () => _onCheckout(context),
    );
    final large = MediaQuery.textScalerOf(context).scale(16) / 16 > 1.3;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 16, 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: large
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                totalBlock,
                const SizedBox(height: AppSpacing.sm),
                button,
              ],
            )
          : Row(
              children: [
                totalBlock,
                const SizedBox(width: AppSpacing.lg),
                Expanded(child: button),
              ],
            ),
    );
  }
}

class _EmptyCart extends StatelessWidget {
  const _EmptyCart({this.onGoToCatalog});
  final VoidCallback? onGoToCatalog;

  @override
  Widget build(BuildContext context) {
    final popular = context
        .watch<MarketProvider>()
        .featuredProducts
        .take(4)
        .toList();

    return SingleChildScrollView(
      child: EmptyState(
        illustration: Illustrations.emptyCart,
        icon: const Icon(
          Icons.shopping_cart_outlined,
          size: 56,
          color: AppColors.brandOrange,
        ),
        headline: 'Корзина пуста',
        body: 'Добавьте товары из каталога — они появятся здесь.',
        actionLabel: 'Открыть каталог',
        onAction: onGoToCatalog,
        brandAction: true,
        bottom: popular.isEmpty
            ? null
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Популярные товары',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    padding: EdgeInsets.zero,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      mainAxisExtent: productCardExtent(context),
                    ),
                    itemCount: popular.length,
                    itemBuilder: (_, i) => ConnectedProductCard(
                      product: popular[i],
                      imageKeyPrefix: 'cart-popular',
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
