import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/product.dart';
import '../providers/auth_provider.dart';
import '../providers/market_provider.dart';
import '../providers/wishlist_provider.dart';
import '../screens/product_detail_screen.dart';
import 'ui/app_product_card.dart';

/// [AppProductCard] wired to cart, wishlist and product details — the same
/// behaviour wherever a product card is shown.
class ConnectedProductCard extends StatefulWidget {
  const ConnectedProductCard({
    super.key,
    required this.product,
    required this.imageKeyPrefix,
    this.compact = false,
  });

  final Product product;
  final String imageKeyPrefix;

  /// Horizontal card (photo left) — see [AppProductCard.compact].
  final bool compact;

  @override
  State<ConnectedProductCard> createState() => _ConnectedProductCardState();
}

class _ConnectedProductCardState extends State<ConnectedProductCard> {
  /// One tag per card on screen: the same product may sit in two shelves.
  final _heroTag = Object();

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final market = context.watch<MarketProvider>();
    final wishlist = context.watch<WishlistProvider>();
    final cartQty = market.cartQuantityFor(product.id);
    final canAdd = product.inStock && cartQty < product.stockQuantity;
    return AppProductCard(
      product: product,
      cartQty: cartQty,
      isFavorite: wishlist.isFavorite(product.id),
      imageKeyPrefix: widget.imageKeyPrefix,
      compact: widget.compact,
      heroTag: _heroTag,
      onTap: () {
        market.recordView(product);
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) =>
                ProductDetailScreen(product: product, heroTag: _heroTag),
          ),
        );
      },
      onFavorite: () async {
        if (!wishlist.isFavorite(product.id)) HapticFeedback.selectionClick();
        final token = await context.read<AuthProvider>().getAccessToken();
        wishlist.toggle(product, accessToken: token);
      },
      onAdd: canAdd ? () => market.addToCart(product) : null,
      onDecrement: () {
        if (cartQty > 1) {
          market.updateQuantity(product.id, cartQty - 1);
        } else {
          market.removeFromCart(product.id);
        }
      },
      onIncrement: canAdd ? () => market.addToCart(product) : null,
    );
  }
}
