import 'package:flutter/material.dart';

/// The client's horizontal «YO market» logo, shown exactly as delivered
/// (2026-12): assets/images/brand/yo_market_logo_line.png — the original
/// transparent PNG, only trimmed of empty margins. Never redrawn or
/// re-arranged in code.
///
/// The square version (assets/images/brand/yo_market_logo.png) is kept for
/// app-icon / splash use.
class YoMarketLogo extends StatelessWidget {
  const YoMarketLogo({super.key, this.height = 48});

  static const asset = 'assets/images/brand/yo_market_logo_line.png';

  /// Pixel size of the asset (width : height), for the layout width.
  static const _aspect = 1911 / 654;

  final double height;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      // Own node — never merged with the header buttons next to it.
      container: true,
      label: 'YO market',
      image: true,
      excludeSemantics: true,
      child: Image.asset(
        asset,
        height: height,
        width: height * _aspect,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
      ),
    );
  }
}
