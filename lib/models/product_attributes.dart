import 'product.dart';

/// Short, meaningful attributes for a product card, taken only from data the
/// API already returns (`size`, `category`, `name`) — nothing is invented.
///
/// - Size («Размер L») is shown only for wearable products (diapers, pants):
///   the API also sends `size: M` for dishwasher tablets, where it means
///   nothing to a shopper.
/// - The consumer pack — «100 шт.», «1 л», «5 л» — comes from the product
///   name. The wholesale box in brackets («(6 шт./кор)») is not a consumer
///   attribute and is skipped.
/// - For diapers the weight range from the name («9–13 кг») is the useful
///   fit hint next to the size.
abstract final class ProductAttributes {
  static final _wearable = RegExp(r'подгуз|трусик', caseSensitive: false);

  /// «100 шт.», «1 л», «2,1 л», «5л», «500 мл» — not followed by «/кор».
  static final _pack = RegExp(
    r'(\d+(?:[.,]\d+)?)\s*(шт|л|мл|кг|г)\.?(?![./]*\s*кор)(?=[\s,.)]|$)',
    caseSensitive: false,
  );

  /// «(9-13 кг)», «(до 6 кг)», «(9-13 кг )».
  static final _weight = RegExp(
    r'\(\s*((?:до\s*)?\d+\s*[-–]?\s*\d*)\s*кг\s*\)',
    caseSensitive: false,
  );

  static bool isWearable(Product p) =>
      _wearable.hasMatch(p.category) || _wearable.hasMatch(p.title);

  /// Attributes in display order, e.g. `['Размер L', '9–13 кг']` or
  /// `['100 шт.']`. Empty when the data has nothing meaningful.
  static List<String> of(Product p) {
    final out = <String>[];
    if (isWearable(p)) {
      if (p.size.isNotEmpty) out.add('Размер ${p.size}');
      final w = _weight.firstMatch(p.title);
      if (w != null) {
        final range = w
            .group(1)!
            .replaceAll(RegExp(r'\s+'), ' ')
            .replaceAll(RegExp(r'\s*[-–]\s*'), '–')
            .trim();
        out.add('$range кг');
      }
      return out;
    }
    // Box quantities («(6 шт./кор)») are removed before looking for the pack.
    final name = p.title.replaceAll(RegExp(r'\([^)]*кор[^)]*\)'), ' ');
    final m = _pack.firstMatch(name);
    if (m != null) {
      final unit = m.group(2)!.toLowerCase();
      out.add('${m.group(1)} $unit${unit == 'шт' ? '.' : ''}');
    } else if (p.packageInfo.isNotEmpty && p.packageInfo != p.size) {
      out.add(p.packageInfo);
    }
    return out;
  }
}
