import 'package:flutter/material.dart';

/// The client's «YO market» logo, shown exactly as delivered (2026-11):
/// assets/images/brand/yo_market_logo.png — the original file, only resized
/// and with the white outside its rounded corners made transparent. Letters,
/// sizes and spacing are never redrawn or re-arranged in code.
class YoMarketLogo extends StatelessWidget {
  const YoMarketLogo({super.key, this.size = 52});

  static const asset = 'assets/images/brand/yo_market_logo.png';

  /// Width and height (the logo is square).
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'YO market',
      image: true,
      excludeSemantics: true,
      child: Image.asset(
        asset,
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
      ),
    );
  }
}
