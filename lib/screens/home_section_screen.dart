import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/product.dart';
import '../providers/market_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/connected_product_card.dart';
import '../widgets/ui/app_illustration.dart';
import '../widgets/ui/empty_state.dart';
import '../widgets/ui/error_state.dart';
import '../widgets/ui/subpage_header.dart';
import 'category_products_screen.dart'
    show ProductGridSkeleton, productCardExtent;

/// A Home product row and what its «Все» opens.
enum HomeSection {
  popular('Популярные товары', 'popular'),
  bestsellers('Хиты продаж', 'sales'),
  newArrivals('Новинки', 'new');

  const HomeSection(this.title, this.sort);

  final String title;

  /// `sort` of `GET /products` — the same request as the Home row.
  final String sort;
}

/// Full product list behind a Home row's «Все»: the same API request as the
/// row (same sort, backend order kept) without the 10-item limit, as a
/// 2-column grid. The complete catalogue stays in the Catalog tab.
class HomeSectionScreen extends StatefulWidget {
  const HomeSectionScreen({super.key, required this.section});

  final HomeSection section;

  @override
  State<HomeSectionScreen> createState() => _HomeSectionScreenState();
}

class _HomeSectionScreenState extends State<HomeSectionScreen> {
  List<Product>? _items;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _failed = false;
      _items = null;
    });
    try {
      final list = await context.read<MarketProvider>().fetchSectionProducts(
        widget.section.sort,
      );
      if (!mounted) return;
      setState(
        () => _items = widget.section == HomeSection.newArrivals
            // Same rule as the Home row: only products flagged `is_new`.
            ? list.where((p) => p.isNew).toList()
            : list,
      );
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    Widget body;
    if (_failed) {
      body = Center(child: ErrorState(onRetry: _load));
    } else if (items == null) {
      body = const ProductGridSkeleton();
    } else if (items.isEmpty) {
      body = const SingleChildScrollView(
        child: EmptyState(
          illustration: Illustrations.emptySearch,
          icon: Icon(
            Icons.inventory_2_outlined,
            size: 48,
            color: AppColors.navyMuted,
          ),
          headline: 'Здесь пока пусто',
          body: 'Товары появятся позже.',
        ),
      );
    } else {
      body = GridView.builder(
        key: Key('section-grid-${widget.section.name}'),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: AppSpacing.md,
          mainAxisSpacing: AppSpacing.md,
          mainAxisExtent: productCardExtent(context),
        ),
        itemCount: items.length,
        itemBuilder: (_, i) =>
            ConnectedProductCard(product: items[i], imageKeyPrefix: 'section'),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.peachBottom,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SubpageHeader(title: widget.section.title),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}
