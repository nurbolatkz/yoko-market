import '../config/app_config.dart';

class ProductCategory {
  const ProductCategory({
    required this.id,
    required this.name,
    this.slug,
    this.imageUrl,
    this.setHome = false,
    this.subcategories = const [],
  });

  final String id;
  final String name;
  final String? slug;
  final String? imageUrl;
  final bool setHome;

  /// Product lines of this category (`subcategories[].name`), API order.
  final List<String> subcategories;

  factory ProductCategory.fromJson(Map<String, dynamic> json) {
    return ProductCategory(
      id: '${json['id']}',
      name: json['name'] as String? ?? '',
      slug: json['slug'] as String?,
      imageUrl: _resolveImageUrl(json['image']),
      setHome: json['set_home'] as bool? ?? false,
      subcategories: (json['subcategories'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map((s) => (s['name'] as String? ?? '').trim())
          .where((n) => n.isNotEmpty)
          .toList(),
    );
  }
}

String? _resolveImageUrl(dynamic value) {
  if (value == null || '$value'.isEmpty) return null;
  final url = '$value';
  if (url.startsWith('http://') || url.startsWith('https://')) return url;
  if (url.startsWith('/')) return '${AppConfig.apiOrigin}$url';
  return null;
}
