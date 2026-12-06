import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Drop-in slots for the designer's pictures.
///
/// Every name below is a file the design doc asks for. Put the PNG into
/// `assets/illustrations/` with exactly that name and it shows up in the
/// next build — no code change. Until then the screen keeps its icon.
///
/// Availability is read once from the asset manifest at start-up
/// ([load]), so a missing file never flashes or logs an error.
abstract final class Illustrations {
  static const dir = 'assets/illustrations/';

  // Empty and error states, 480×480 px (160 pt).
  static const stateOffline = 'state_offline.png';
  static const stateSignIn = 'state_sign_in.png';
  static const emptyCart = 'empty_cart.png';
  static const emptyFavorites = 'empty_favorites.png';
  static const emptyOrders = 'empty_orders.png';
  static const emptySearch = 'empty_search.png';
  static const emptyNotifications = 'empty_notifications.png';
  static const emptyAddresses = 'empty_addresses.png';
  static const emptyCoins = 'empty_coins.png';
  static const emptyGiveaways = 'empty_giveaways.png';

  // Home «Полезное» tiles, 420×340 px.
  static const tileGiftCard = 'tile_gift_card.png';
  static const tileGiveaway = 'tile_giveaway.png';

  /// Gift occasion sticker, 400×400 px: `occasion_<id>.png`. Used when the
  /// backend sends no `image_url` for the occasion.
  static String occasion(String id) => 'occasion_$id.png';

  static Set<String> _available = const {};

  /// Reads which illustrations the build carries. Call once before runApp.
  static Future<void> load([AssetBundle? bundle]) async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(
        bundle ?? rootBundle,
      );
      _available = manifest
          .listAssets()
          .where((a) => a.startsWith(dir))
          .toSet();
    } catch (_) {
      _available = const {};
    }
  }

  /// Asset path of [name] when the file is in the build, else null.
  static String? path(String name) {
    final p = '$dir$name';
    return _available.contains(p) ? p : null;
  }

  @visibleForTesting
  static set debugAvailable(Set<String> names) =>
      _available = {for (final n in names) '$dir$n'};
}

/// The illustration [name] at [width]×[height] when its file is present,
/// otherwise [fallback] (usually the icon the screen had before).
class AppIllustration extends StatelessWidget {
  const AppIllustration(
    this.name, {
    super.key,
    required this.width,
    required this.height,
    required this.fallback,
  });

  final String name;
  final double width;
  final double height;
  final Widget fallback;

  @override
  Widget build(BuildContext context) {
    final path = Illustrations.path(name);
    if (path == null) return fallback;
    return Image.asset(
      path,
      key: ValueKey('illustration-$name'),
      width: width,
      height: height,
      fit: BoxFit.contain,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => fallback,
    );
  }
}
