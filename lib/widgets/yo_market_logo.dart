import 'package:flutter/material.dart';

/// «YO market» wordmark for the app header (client mockup: «YO» with the
/// cart in the «O» + «market»).
///
/// The letters are taken from the client's logo file (2026-11), not drawn
/// with a font: assets/images/brand/yo_market_wordmark.png, 1200 × 218 px
/// with a transparent background — sharp up to ~400 pt wide on 3× screens.
class YoMarketLogo extends StatelessWidget {
  const YoMarketLogo({super.key, this.height = 36});

  static const asset = 'assets/images/brand/yo_market_wordmark.png';

  /// Height of the wordmark (the «YO» letters).
  final double height;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'YO market',
      image: true,
      excludeSemantics: true,
      child: Image.asset(
        asset,
        height: height,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        // Width follows the file's aspect ratio (1200 : 218).
        width: height * 1200 / 218,
      ),
    );
  }
}
