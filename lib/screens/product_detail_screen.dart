import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/product.dart';
import '../providers/auth_provider.dart';
import '../providers/market_provider.dart';
import '../providers/wishlist_provider.dart';
import '../services/catalog_api.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/product/product_recommendations.dart';
import '../widgets/product/product_reviews.dart';
import '../widgets/product_image.dart';
import '../widgets/ui/brand_button.dart';
import '../widgets/ui/brand_segmented.dart';
import '../widgets/ui/brand_stepper.dart';
import '../widgets/ui/motion.dart';

/// Product page in the YO market style.
///
/// Structure after the Sandyq detail screen the client liked (full-width
/// photo, floating round buttons, a white sheet that overlaps the photo,
/// section blocks) with the client mockup's elements: size badge, «− 1 +»,
/// «Описание | Характеристики», «Добавить в корзину», «Вас могут
/// заинтересовать».
///
/// Opens instantly with the product it was given; details and variants load
/// in the background. A failed load leaves the page usable and offers
/// «Повторить» instead of replacing it with an error screen.
class ProductDetailScreen extends StatefulWidget {
  const ProductDetailScreen({super.key, required this.product, this.heroTag});

  final Product product;

  /// From the card that opened this page — its photo flies in.
  final Object? heroTag;

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  late Product _baseProduct;
  late Product _activeProduct;
  List<ProductVariant> _variants = [];
  int _qty = 1;
  int _galleryPage = 0;
  int _tab = 0;
  final _pageCtrl = PageController();
  bool _detailLoading = true;
  String? _detailError;

  /// «✓ Добавлено» on the button for a moment after adding.
  bool _justAdded = false;
  Timer? _addedTimer;

  @override
  void initState() {
    super.initState();
    _baseProduct = widget.product;
    _activeProduct = widget.product;
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadDetail());
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    _addedTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadDetail() async {
    setState(() {
      _detailLoading = true;
      _detailError = null;
    });
    try {
      final result = await context.read<MarketProvider>().getProductById(
        _baseProduct.id,
      );
      if (!mounted) return;
      setState(() {
        _baseProduct = result.product;
        _activeProduct = result.product;
        _variants = result.variants;
        _detailLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _detailLoading = false;
        _detailError = 'Не удалось загрузить подробности';
      });
    }
  }

  void _selectVariant(ProductVariant v) {
    setState(() {
      _activeProduct = _productFromVariant(v);
      _qty = 1;
      _galleryPage = 0;
      if (_pageCtrl.hasClients) _pageCtrl.jumpToPage(0);
    });
  }

  Product _productFromVariant(ProductVariant v) => Product(
    id: v.id,
    title: _baseProduct.title,
    description: _baseProduct.description,
    price: v.price,
    originalPrice: v.originalPrice,
    imageUrl: v.heroUrl ?? _baseProduct.imageUrl,
    imageUrls: v.heroUrl != null ? [v.heroUrl!] : _baseProduct.imageUrls,
    specs: _baseProduct.specs,
    category: _baseProduct.category,
    packageInfo: v.size != 'ONE' ? v.size : '',
    subcategory: _baseProduct.subcategory,
    size: v.size != 'ONE' ? v.size : '',
    isNew: _baseProduct.isNew,
    inStock: v.inStock,
    stockQuantity: v.stockQty,
    rating: _baseProduct.rating,
    reviewCount: _baseProduct.reviewCount,
  );

  /// The base product is itself one of the sizes unless it is «ONE».
  bool get _baseIsSize => _baseProduct.size.isNotEmpty;

  Future<void> _toggleFavorite() async {
    HapticFeedback.selectionClick();
    final token = await context.read<AuthProvider>().getAccessToken();
    if (!mounted) return;
    context.read<WishlistProvider>().toggle(_activeProduct, accessToken: token);
  }

  void _addToCart() {
    context.read<MarketProvider>().addToCartWithQty(_activeProduct, _qty);
    HapticFeedback.lightImpact();
    _addedTimer?.cancel();
    setState(() {
      _justAdded = true;
      _qty = 1;
    });
    _addedTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _justAdded = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = _activeProduct;
    final market = context.watch<MarketProvider>();
    final isFav = context.watch<WishlistProvider>().isFavorite(p.id);
    final inCart = market.cartQuantityFor(p.id);
    final available = (p.stockQuantity - inCart).clamp(0, p.stockQuantity);
    final canAdd = p.inStock && available > 0 && _qty <= available;

    final hasDescription = p.description.trim().isNotEmpty;
    final specs = _specRows(p);

    return Scaffold(
      backgroundColor: AppColors.peachBottom,
      body: CustomScrollView(
        key: const Key('detail-scroll'),
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Gallery(
                  heroTag: widget.heroTag,
                  product: p,
                  pageCtrl: _pageCtrl,
                  currentPage: _galleryPage,
                  onPageChanged: (i) => setState(() => _galleryPage = i),
                  isFavorite: isFav,
                  onFavorite: _toggleFavorite,
                ),
                Transform.translate(
                  // The sheet overlaps the photo, as in the reference; later
                  // children of a Column paint on top.
                  offset: const Offset(0, -28),
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(28),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.ink.withValues(alpha: 0.06),
                          blurRadius: 16,
                          offset: const Offset(0, -6),
                        ),
                      ],
                    ),
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Badges(product: p),
                        Text(
                          p.title,
                          key: const Key('detail-title'),
                          style: const TextStyle(
                            color: AppColors.ink,
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        _SizeAndStock(product: p, inCart: inCart),
                        const SizedBox(height: AppSpacing.lg),
                        _Price(product: p),
                        if (p.reviewCount > 0) ...[
                          const SizedBox(height: AppSpacing.sm),
                          _RatingLine(product: p),
                        ],
                        if (_variants.isNotEmpty) ...[
                          const SizedBox(height: AppSpacing.x2l),
                          _SizePicker(
                            activeId: p.id,
                            base: _baseProduct,
                            baseIsSize: _baseIsSize,
                            variants: _variants,
                            onSelect: _selectVariant,
                          ),
                        ],
                        if (_detailError != null) ...[
                          const SizedBox(height: AppSpacing.lg),
                          _InlineRetry(
                            message: _detailError!,
                            onRetry: _loadDetail,
                          ),
                        ] else if (_detailLoading && _variants.isEmpty) ...[
                          const SizedBox(height: AppSpacing.lg),
                          const LinearProgressIndicator(
                            minHeight: 2,
                            color: AppColors.brandOrange,
                            backgroundColor: AppColors.peachSoft,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (hasDescription || specs.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                child: _InfoTabs(
                  description: hasDescription ? p.description.trim() : null,
                  specs: specs,
                  tab: _tab,
                  onTab: (i) => setState(() => _tab = i),
                ),
              ),
            ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: const BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: AppRadii.cardBorder,
                ),
                child: ProductReviews(productId: _baseProduct.id),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 28, bottom: 24),
              child: ProductRecommendations(
                key: ValueKey(_baseProduct.id),
                product: _baseProduct,
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: _BuyBar(
        product: p,
        qty: _qty,
        inCart: inCart,
        canAdd: canAdd,
        justAdded: _justAdded,
        onIncrement: p.inStock && _qty < available
            ? () => setState(() => _qty++)
            : null,
        onDecrement: _qty > 1 ? () => setState(() => _qty--) : null,
        onAddToCart: canAdd ? _addToCart : null,
      ),
    );
  }

  /// «Характеристики»: what the API knows about the product — its own
  /// `specs` first, then line, size and category. Nothing is made up.
  static List<MapEntry<String, String>> _specRows(Product p) {
    final rows = <MapEntry<String, String>>[
      for (final e in p.specs.entries)
        if ('${e.value}'.trim().isNotEmpty) MapEntry(e.key, '${e.value}'),
    ];
    bool has(String k) => rows.any((r) => r.key.toLowerCase() == k);
    if (p.subcategory.isNotEmpty && !has('линейка')) {
      rows.add(MapEntry('Линейка', p.subcategory));
    }
    if (p.size.isNotEmpty && !has('размер')) {
      rows.add(MapEntry('Размер', p.size));
    }
    if (p.category.isNotEmpty && !has('категория')) {
      rows.add(MapEntry('Категория', p.category));
    }
    return rows;
  }
}

// ── Gallery ────────────────────────────────────────────────────────────────────

class _Gallery extends StatelessWidget {
  const _Gallery({
    this.heroTag,
    required this.product,
    required this.pageCtrl,
    required this.currentPage,
    required this.onPageChanged,
    required this.isFavorite,
    required this.onFavorite,
  });

  final Object? heroTag;
  final Product product;
  final PageController pageCtrl;
  final int currentPage;
  final ValueChanged<int> onPageChanged;
  final bool isFavorite;
  final VoidCallback onFavorite;

  @override
  Widget build(BuildContext context) {
    final urls = product.imageUrls.isNotEmpty
        ? product.imageUrls
        : (product.imageUrl.isNotEmpty ? [product.imageUrl] : <String>[]);
    final top = MediaQuery.paddingOf(context).top;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final width = MediaQuery.sizeOf(context).width;
    // Sharp on 3× screens without decoding more than needed.
    final decode = (width * MediaQuery.devicePixelRatioOf(context))
        .clamp(800, 1600)
        .round();
    Widget photo(String url, {Key? key, bool hero = false}) {
      final image = ProductImage(
        key: key,
        imageUrl: url,
        background: AppColors.surface,
        cacheWidth: decode,
        padding: EdgeInsets.zero,
      );
      final tag = heroTag;
      return hero && tag != null ? Hero(tag: tag, child: image) : image;
    }

    return Container(
      color: AppColors.surface,
      child: Stack(
        children: [
          SizedBox(
            height: width * 0.9 + top,
            child: Padding(
              // Below the status bar; the bottom 28 dp hide under the sheet.
              padding: EdgeInsets.fromLTRB(40, top + 8, 40, 36),
              child: urls.length <= 1
                  ? photo(
                      urls.isEmpty ? '' : urls.first,
                      key: const Key('detail-image'),
                      hero: true,
                    )
                  : PageView.builder(
                      key: const Key('detail-gallery'),
                      controller: pageCtrl,
                      onPageChanged: onPageChanged,
                      itemCount: urls.length,
                      itemBuilder: (_, i) => photo(urls[i], hero: i == 0),
                    ),
            ),
          ),
          if (urls.length > 1)
            Positioned(
              left: 0,
              right: 0,
              bottom: 40,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < urls.length; i++)
                    AnimatedContainer(
                      duration: reduce
                          ? Duration.zero
                          : const Duration(milliseconds: 200),
                      curve: Curves.easeOut,
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: i == currentPage ? 18 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: i == currentPage
                            ? AppColors.brandOrange
                            : AppColors.border,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                ],
              ),
            ),
          Positioned(
            top: top + 8,
            left: 12,
            child: _RoundButton(
              key: const Key('detail-back'),
              tooltip: 'Назад',
              icon: Icons.arrow_back_ios_new_rounded,
              onTap: () => Navigator.of(context).maybePop(),
            ),
          ),
          Positioned(
            top: top + 8,
            right: 12,
            child: _RoundButton(
              key: const Key('detail-favorite'),
              tooltip: isFavorite ? 'Убрать из избранного' : 'В избранное',
              icon: isFavorite
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              color: isFavorite ? AppColors.brandRed : AppColors.ink,
              iconWidget: FavoriteHeart(isFavorite: isFavorite),
              onTap: onFavorite,
            ),
          ),
        ],
      ),
    );
  }
}

/// 44 dp white circle over the photo (Sandyq's floating back button).
class _RoundButton extends StatelessWidget {
  const _RoundButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.color = AppColors.ink,
    this.iconWidget,
  });

  /// Replaces the plain icon (the favourite heart animates itself).
  final Widget? iconWidget;
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        excludeSemantics: true,
        child: Material(
          color: AppColors.surface,
          shape: const CircleBorder(),
          elevation: 2,
          shadowColor: AppColors.ink.withValues(alpha: 0.3),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: 48,
              height: 48,
              child: iconWidget != null
                  ? Center(child: iconWidget)
                  : AnimatedSwitcher(
                      duration: reduce
                          ? Duration.zero
                          : const Duration(milliseconds: 150),
                      transitionBuilder: (child, a) => ScaleTransition(
                        // From 0.6, never from 0 (Emil: nothing appears from nothing).
                        scale: Tween(begin: 0.6, end: 1.0).animate(a),
                        child: FadeTransition(opacity: a, child: child),
                      ),
                      child: Icon(
                        icon,
                        key: ValueKey(icon),
                        size: 22,
                        color: color,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Header blocks ──────────────────────────────────────────────────────────────

class _Badges extends StatelessWidget {
  const _Badges({required this.product});
  final Product product;

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[
      if (product.subcategory.isNotEmpty)
        _Badge(
          label: product.subcategory,
          background: AppColors.peachSoft,
          foreground: AppColors.brandRed,
        ),
      if (product.isNew)
        const _Badge(
          label: 'Новинка',
          background: AppColors.brandYellow,
          foreground: AppColors.ink,
        ),
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Wrap(spacing: 8, runSpacing: 6, children: items),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: AppRadii.chipBorder,
      ),
      child: Text(
        label,
        style: TextStyle(
          color: foreground,
          fontSize: 12.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

/// Mockup's big «M» size badge next to the stock state.
class _SizeAndStock extends StatelessWidget {
  const _SizeAndStock({required this.product, required this.inCart});
  final Product product;
  final int inCart;

  @override
  Widget build(BuildContext context) {
    final p = product;
    final stockText = !p.inStock
        ? 'Нет в наличии'
        : p.stockQuantity <= 5
        ? 'Осталось ${p.stockQuantity} шт.'
        : 'В наличии';
    final stockColor = !p.inStock
        ? AppColors.error
        : p.stockQuantity <= 5
        ? AppColors.warn
        : AppColors.success;

    return Wrap(
      spacing: 12,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (p.size.isNotEmpty)
          Container(
            key: const Key('detail-size-badge'),
            constraints: const BoxConstraints(minWidth: 44, minHeight: 36),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: const BoxDecoration(
              gradient: AppGradients.brand,
              borderRadius: AppRadii.buttonBorder,
            ),
            child: Text(
              p.size,
              textAlign: TextAlign.center,
              semanticsLabel: 'Размер ${p.size}',
              style: const TextStyle(
                color: AppColors.surface,
                fontSize: 20,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              p.inStock
                  ? Icons.check_circle_rounded
                  : Icons.remove_circle_outline_rounded,
              size: 18,
              color: stockColor,
            ),
            const SizedBox(width: 6),
            Text(
              stockText,
              key: const Key('detail-stock'),
              style: TextStyle(
                color: stockColor,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        if (inCart > 0)
          Text(
            'В корзине: $inCart шт.',
            key: const Key('detail-in-cart'),
            style: const TextStyle(
              color: AppColors.navyMuted,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
      ],
    );
  }
}

class _Price extends StatelessWidget {
  const _Price({required this.product});
  final Product product;

  @override
  Widget build(BuildContext context) {
    final p = product;
    final old = p.originalPrice;
    final hasSale = old != null && old > p.price;
    final pct = hasSale ? ((old - p.price) / old * 100).round() : 0;

    return Wrap(
      spacing: 10,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          formatMoney(p.price.round()),
          key: const Key('detail-price'),
          style: TextStyle(
            color: hasSale ? AppColors.brandRed : AppColors.ink,
            fontSize: 28,
            fontWeight: FontWeight.w900,
          ),
        ),
        if (hasSale) ...[
          Text(
            formatMoney(old.round()),
            style: const TextStyle(
              color: AppColors.navyMuted,
              fontSize: 16,
              decoration: TextDecoration.lineThrough,
              decorationColor: AppColors.navyMuted,
            ),
          ),
          if (pct > 0)
            _Badge(
              label: '−$pct %',
              background: AppColors.brandRed,
              foreground: AppColors.surface,
            ),
        ],
      ],
    );
  }
}

class _RatingLine extends StatelessWidget {
  const _RatingLine({required this.product});
  final Product product;

  @override
  Widget build(BuildContext context) {
    final n = product.reviewCount;
    return Row(
      children: [
        RatingStars(rating: product.rating, size: 16),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            '${product.rating.toStringAsFixed(1)} · '
            '$n ${pluralRu(n, 'отзыв', 'отзыва', 'отзывов')}',
            style: const TextStyle(color: AppColors.navyMuted, fontSize: 13.5),
          ),
        ),
      ],
    );
  }
}

// ── Sizes ──────────────────────────────────────────────────────────────────────

class _SizePicker extends StatelessWidget {
  const _SizePicker({
    required this.activeId,
    required this.base,
    required this.baseIsSize,
    required this.variants,
    required this.onSelect,
  });

  final String activeId;
  final Product base;
  final bool baseIsSize;
  final List<ProductVariant> variants;
  final ValueChanged<ProductVariant> onSelect;

  @override
  Widget build(BuildContext context) {
    final options = <ProductVariant>[
      if (baseIsSize)
        ProductVariant(
          id: base.id,
          size: base.size,
          price: base.price,
          originalPrice: base.originalPrice,
          stockQty: base.stockQuantity,
          heroUrl: base.imageUrl.isNotEmpty ? base.imageUrl : null,
        ),
      ...variants.where((v) => v.id != base.id),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Размер',
          style: TextStyle(
            color: AppColors.ink,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final v in options)
              _SizeOption(
                key: Key('size-${v.size}'),
                variant: v,
                selected: v.id == activeId,
                onTap: v.id == activeId ? null : () => onSelect(v),
              ),
          ],
        ),
      ],
    );
  }
}

class _SizeOption extends StatelessWidget {
  const _SizeOption({
    super.key,
    required this.variant,
    required this.selected,
    required this.onTap,
  });

  final ProductVariant variant;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final v = variant;
    final label = v.size == 'ONE' ? 'Один размер' : v.size;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final fg = selected
        ? AppColors.surface
        : v.inStock
        ? AppColors.ink
        : AppColors.navyMuted;
    return Semantics(
      button: true,
      selected: selected,
      label:
          '$label, ${formatMoney(v.price.round())}'
          '${v.inStock ? '' : ', нет в наличии'}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: reduce ? Duration.zero : const Duration(milliseconds: 150),
          curve: Curves.easeOut,
          constraints: const BoxConstraints(minWidth: 64, minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            gradient: selected ? AppGradients.brand : null,
            color: selected ? null : AppColors.surface,
            borderRadius: AppRadii.buttonBorder,
            border: Border.all(
              color: selected ? Colors.transparent : AppColors.border,
              width: 1.5,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: fg,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  decoration: v.inStock ? null : TextDecoration.lineThrough,
                ),
              ),
              Text(
                formatMoney(v.price.round()),
                style: TextStyle(
                  color: selected
                      ? AppColors.surface.withValues(alpha: 0.9)
                      : AppColors.navyMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Description / characteristics ──────────────────────────────────────────────

class _InfoTabs extends StatelessWidget {
  const _InfoTabs({
    required this.description,
    required this.specs,
    required this.tab,
    required this.onTab,
  });

  final String? description;
  final List<MapEntry<String, String>> specs;
  final int tab;
  final ValueChanged<int> onTab;

  @override
  Widget build(BuildContext context) {
    final hasDesc = description != null;
    final hasSpecs = specs.isNotEmpty;
    final both = hasDesc && hasSpecs;
    final showDesc = hasDesc && (!both || tab == 0);
    final reduce = MediaQuery.disableAnimationsOf(context);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadii.cardBorder,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (both) ...[
            BrandSegmented(
              key: const Key('detail-tabs'),
              segments: const ['Описание', 'Характеристики'],
              selected: tab,
              onChanged: onTab,
            ),
            const SizedBox(height: AppSpacing.lg),
          ] else
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                hasDesc ? 'Описание' : 'Характеристики',
                style: const TextStyle(
                  color: AppColors.ink,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          AnimatedSize(
            duration: reduce
                ? Duration.zero
                : const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: reduce
                  ? Duration.zero
                  : const Duration(milliseconds: 150),
              child: showDesc
                  ? _Description(
                      key: const ValueKey('desc'),
                      text: description!,
                    )
                  : _Specs(key: const ValueKey('specs'), rows: specs),
            ),
          ),
        ],
      ),
    );
  }
}

class _Description extends StatefulWidget {
  const _Description({super.key, required this.text});
  final String text;

  @override
  State<_Description> createState() => _DescriptionState();
}

class _DescriptionState extends State<_Description> {
  static const _collapsedLines = 5;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(color: AppColors.ink, fontSize: 15, height: 1.5);
    return LayoutBuilder(
      builder: (context, c) {
        final tp = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          maxLines: _collapsedLines,
          textDirection: TextDirection.ltr,
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: c.maxWidth);
        final long = tp.didExceedMaxLines;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.text,
              key: const Key('detail-description'),
              maxLines: _expanded || !long ? null : _collapsedLines,
              overflow: _expanded || !long ? null : TextOverflow.ellipsis,
              style: style,
            ),
            if (long)
              TextButton(
                onPressed: () => setState(() => _expanded = !_expanded),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.brandRed,
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(48, 40),
                ),
                child: Text(
                  _expanded ? 'Свернуть' : 'Читать полностью',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Specs extends StatelessWidget {
  const _Specs({super.key, required this.rows});
  final List<MapEntry<String, String>> rows;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const Key('detail-specs'),
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const Divider(height: 1, color: AppColors.border),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 4,
                  child: Text(
                    rows[i].key,
                    style: const TextStyle(
                      color: AppColors.navyMuted,
                      fontSize: 14,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  flex: 5,
                  child: Text(
                    rows[i].value,
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      color: AppColors.ink,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _InlineRetry extends StatelessWidget {
  const _InlineRetry({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('detail-retry'),
      padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
      decoration: const BoxDecoration(
        color: AppColors.peachBottom,
        borderRadius: AppRadii.inputBorder,
      ),
      child: Row(
        children: [
          const Icon(
            Icons.wifi_off_rounded,
            size: 18,
            color: AppColors.navyMuted,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: AppColors.navyMuted,
                fontSize: 13.5,
              ),
            ),
          ),
          TextButton(
            onPressed: onRetry,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.brandRed,
              minimumSize: const Size(48, 44),
            ),
            child: const Text(
              'Повторить',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Buy bar ────────────────────────────────────────────────────────────────────

class _BuyBar extends StatelessWidget {
  const _BuyBar({
    required this.product,
    required this.qty,
    required this.inCart,
    required this.canAdd,
    required this.justAdded,
    required this.onIncrement,
    required this.onDecrement,
    required this.onAddToCart,
  });

  final Product product;
  final int qty;
  final int inCart;
  final bool canAdd;
  final bool justAdded;
  final VoidCallback? onIncrement;
  final VoidCallback? onDecrement;
  final VoidCallback? onAddToCart;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final String label;
    if (!product.inStock) {
      label = 'Нет в наличии';
    } else if (!canAdd && inCart > 0) {
      label = 'Всё уже в корзине';
    } else {
      label = 'Добавить в корзину';
    }

    final button = Stack(
      children: [
        BrandButton(
          key: const Key('detail-add-to-cart'),
          label: label,
          onPressed: onAddToCart,
        ),
        // «✓ Добавлено» crossfades over the label for a moment.
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: justAdded ? 1 : 0,
              duration: reduce
                  ? Duration.zero
                  : const Duration(milliseconds: 150),
              child: Container(
                decoration: const BoxDecoration(
                  color: AppColors.success,
                  borderRadius: AppRadii.buttonBorder,
                ),
                alignment: Alignment.center,
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.check_rounded, color: AppColors.surface),
                    SizedBox(width: 6),
                    Text(
                      'Добавлено',
                      key: Key('detail-added'),
                      style: TextStyle(
                        color: AppColors.surface,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );

    final large = MediaQuery.textScalerOf(context).scale(16) / 16 > 1.3;
    final stepper = BrandStepper(
      keyPrefix: 'detail',
      removesAtOne: false,
      value: qty,
      onDecrement: onDecrement,
      onIncrement: onIncrement,
    );

    return Container(
      padding: EdgeInsets.fromLTRB(
        12,
        10,
        16,
        10 + MediaQuery.paddingOf(context).bottom,
      ),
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
      child: !product.inStock
          ? button
          : large
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(child: stepper),
                const SizedBox(height: AppSpacing.sm),
                button,
              ],
            )
          : Row(
              children: [
                stepper,
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: button),
              ],
            ),
    );
  }
}
