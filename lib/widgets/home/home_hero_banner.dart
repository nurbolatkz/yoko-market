import 'package:flutter/material.dart';

import '../../models/banner_item.dart';
import '../../theme/app_theme.dart';
import '../../utils/app_image.dart';
import '../ui/skeleton.dart';

/// Banner proportions on Home. Backend banners are 1942×809 (≈2.4:1), so a
/// ready banner fits exactly and its baked-in text is never cropped.
const double kHeroBannerAspect = 2.4;

/// How an illustration banner arranges its Flutter-drawn copy and photo.
enum HeroBannerLayout {
  /// Standard widths: copy over the left part of the photo, faces clear on
  /// the right (the approved composition).
  horizontal,

  /// Narrow screens (< 340 pt): copy and photo in separate regions side by
  /// side — the copy never covers the faces.
  compact,

  /// Large accessibility text: photo on top, then heading, description and
  /// CTA at full width.
  stacked;

  /// Chosen from the available width and the user's text size.
  static HeroBannerLayout of(BuildContext context, double width) {
    if (MediaQuery.textScalerOf(context).scale(10) > 13) return stacked;
    if (width < 340) return compact;
    return horizontal;
  }
}

/// Home hero carousel (YO market design).
///
/// Two image formats, decided by [BannerItem.imageKind]:
/// - **ready** — the image already contains the text: shown whole
///   (`BoxFit.contain`, 2.4:1), Flutter adds no text on top;
/// - **illustration** — an image without text: Flutter draws the full title,
///   subtitle and — only when the banner has a working action — the CTA, in
///   one of three [HeroBannerLayout]s. Nothing is truncated: the carousel
///   height is measured from the actual copy, not fixed.
/// A banner without an image becomes a text card.
class HomeHeroCarousel extends StatefulWidget {
  const HomeHeroCarousel({
    super.key,
    required this.banners,
    required this.onOpen,
    required this.onAction,
  });

  final List<BannerItem> banners;

  /// Tap on the banner itself → banner details.
  final ValueChanged<BannerItem> onOpen;

  /// CTA of an illustration banner → its category / product.
  final ValueChanged<BannerItem> onAction;

  @override
  State<HomeHeroCarousel> createState() => _HomeHeroCarouselState();
}

class _HomeHeroCarouselState extends State<HomeHeroCarousel> {
  final _ctrl = PageController();
  int _current = 0;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final banners = widget.banners;
    if (banners.isEmpty) return const SizedBox.shrink();
    final reduce = MediaQuery.disableAnimationsOf(context);
    return LayoutBuilder(
      builder: (context, c) {
        final width = c.maxWidth;
        final layout = HeroBannerLayout.of(context, width);
        // Every page gets the height of the tallest one — measured, so the
        // copy is always complete.
        var height = 0.0;
        // Pages before the last have an 8 pt gap on the right, so a card
        // is that much narrower than the carousel — measure at card width.
        final cardWidth = banners.length > 1 ? width - AppSpacing.sm : width;
        for (final b in banners) {
          final h = heroBannerHeight(context, b, cardWidth, layout);
          if (h > height) height = h;
        }
        void go(int i) {
          if (i < 0 || i >= banners.length) return;
          reduce
              ? _ctrl.jumpToPage(i)
              : _ctrl.animateToPage(
                  i,
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOutCubic,
                );
        }

        return Column(
          children: [
            Semantics(
              // VoiceOver: «Баннер 1 из 4», swipe up / down to change.
              container: true,
              label: 'Баннер ${_current + 1} из ${banners.length}',
              onIncrease: _current < banners.length - 1
                  ? () => go(_current + 1)
                  : null,
              onDecrease: _current > 0 ? () => go(_current - 1) : null,
              child: SizedBox(
                height: height,
                child: PageView.builder(
                  key: const Key('home-hero'),
                  controller: _ctrl,
                  itemCount: banners.length,
                  onPageChanged: (i) => setState(() => _current = i),
                  itemBuilder: (context, i) => Padding(
                    padding: EdgeInsets.only(
                      right: i < banners.length - 1 ? AppSpacing.sm : 0,
                    ),
                    child: _HeroCard(
                      banner: banners[i],
                      layout: layout,
                      onOpen: () => widget.onOpen(banners[i]),
                      onAction: () => widget.onAction(banners[i]),
                    ),
                  ),
                ),
              ),
            ),
            if (banners.length > 1) ...[
              const SizedBox(height: AppSpacing.sm),
              _Dots(count: banners.length, current: _current),
            ],
          ],
        );
      },
    );
  }
}

// ── Sizes and measuring ───────────────────────────────────────────────────────

const double _titleSize = 20;
const double _subtitleSize = 14;
const double _ctaSize = 15;
const _copyPadding = EdgeInsets.fromLTRB(16, 14, 12, 14);

/// Share of the card width used by the copy in [HeroBannerLayout.horizontal]
/// (faces on the right stay clear) and [HeroBannerLayout.compact].
const double _horizontalCopy = 0.56;
const double _compactCopy = 0.6;

/// Photo height in [HeroBannerLayout.stacked]: a 2:1 band above the copy.
const double _stackedPhotoAspect = 2.0;

TextStyle _title(BuildContext c) => DefaultTextStyle.of(c).style.merge(
  const TextStyle(
    color: AppColors.ink,
    fontSize: _titleSize,
    height: 1.15,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.3,
  ),
);

TextStyle _subtitle(BuildContext c) => DefaultTextStyle.of(c).style.merge(
  const TextStyle(color: AppColors.ink, fontSize: _subtitleSize, height: 1.3),
);

TextStyle _cta(BuildContext c) => DefaultTextStyle.of(c).style.merge(
  const TextStyle(
    color: AppColors.surface,
    fontSize: _ctaSize,
    height: 1.25,
    fontWeight: FontWeight.w600,
  ),
);

String _ctaLabel(BannerItem b) => b.actionLabel?.isNotEmpty == true
    ? b.actionLabel!
    : (b.actionType == 'product' ? 'Смотреть товар' : 'К покупкам');

double _textHeight(
  BuildContext context,
  String text,
  TextStyle style,
  double w,
) {
  final tp = TextPainter(
    text: TextSpan(text: text, style: style),
    textScaler: MediaQuery.textScalerOf(context),
    textDirection: Directionality.of(context),
  )..layout(maxWidth: w < 1 ? 1 : w);
  final h = tp.height;
  tp.dispose();
  return h;
}

/// Height of the full copy block (title, subtitle, CTA) at [width].
double _copyHeight(BuildContext context, BannerItem b, double width) {
  final inner = width - _copyPadding.horizontal;
  var h =
      _copyPadding.vertical +
      _textHeight(context, b.title, _title(context), inner);
  final sub = b.subtitle;
  if (sub != null && sub.isNotEmpty) {
    h += 4 + _textHeight(context, sub, _subtitle(context), inner);
  }
  if (b.hasAction) {
    // CTA: 16 + label + 4 + 16 icon + 16 padding; the label wraps if needed.
    final label = _textHeight(context, _ctaLabel(b), _cta(context), inner - 52);
    final cta = label + 16;
    h +=
        AppSpacing.sm + (cta < AppSpacing.minTouch ? AppSpacing.minTouch : cta);
  }
  return h;
}

/// Height one banner needs at [width] in [layout]. Public for tests.
double heroBannerHeight(
  BuildContext context,
  BannerItem b,
  double width,
  HeroBannerLayout layout,
) {
  final image = width / kHeroBannerAspect;
  if (b.imageUrl == null) {
    final copy = _copyHeight(context, b, width - 32);
    return copy < 96 ? 96 : copy;
  }
  if (!b.isIllustration) return image;
  switch (layout) {
    case HeroBannerLayout.horizontal:
      final copy = _copyHeight(context, b, width * _horizontalCopy);
      return copy > image ? copy : image;
    case HeroBannerLayout.compact:
      final copy = _copyHeight(context, b, width * _compactCopy);
      return copy > image ? copy : image;
    case HeroBannerLayout.stacked:
      return width / _stackedPhotoAspect + _copyHeight(context, b, width);
  }
}

/// Loading placeholder with the banner's final proportions (no jump).
class HomeHeroSkeleton extends StatelessWidget {
  const HomeHeroSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const AspectRatio(
      aspectRatio: kHeroBannerAspect,
      child: Skeleton(height: double.infinity, radius: AppRadii.card),
    );
  }
}

// ── Cards ─────────────────────────────────────────────────────────────────────

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.banner,
    required this.layout,
    required this.onOpen,
    required this.onAction,
  });

  final BannerItem banner;
  final HeroBannerLayout layout;
  final VoidCallback onOpen;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final url = banner.imageUrl;
    final Widget child;
    if (url == null) {
      child = _TextCard(banner: banner);
    } else if (banner.isIllustration) {
      child = _IllustrationCard(
        banner: banner,
        url: url,
        layout: layout,
        onAction: onAction,
      );
    } else {
      child = _ReadyImage(banner: banner, url: url);
    }
    return Semantics(
      button: true,
      label: banner.title,
      child: GestureDetector(
        onTap: onOpen,
        child: ClipRRect(borderRadius: AppRadii.cardBorder, child: child),
      ),
    );
  }
}

/// Finished banner with baked-in text: whole image, nothing drawn on top.
class _ReadyImage extends StatelessWidget {
  const _ReadyImage({required this.banner, required this.url});

  final BannerItem banner;
  final String url;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final px = (c.maxWidth * MediaQuery.devicePixelRatioOf(context))
            .ceil()
            .clamp(600, 2048);
        return ColoredBox(
          color: AppColors.peachSoft,
          child: Image(
            image: appImageProviderSized(url, px),
            fit: BoxFit.contain,
            width: double.infinity,
            height: double.infinity,
            semanticLabel: banner.title,
            loadingBuilder: (context, child, progress) => progress == null
                ? child
                : const Skeleton(height: double.infinity, radius: 0),
            errorBuilder: (_, _, _) => _TextCard(banner: banner),
          ),
        );
      },
    );
  }
}

/// Image without text: Flutter draws the complete copy, never over faces.
class _IllustrationCard extends StatelessWidget {
  const _IllustrationCard({
    required this.banner,
    required this.url,
    required this.layout,
    required this.onAction,
  });

  final BannerItem banner;
  final String url;
  final HeroBannerLayout layout;
  final VoidCallback onAction;

  Widget _photo(BuildContext context, double width) {
    final px = (width * MediaQuery.devicePixelRatioOf(context)).ceil().clamp(
      600,
      2048,
    );
    return Image(
      image: appImageProviderSized(url, px),
      fit: BoxFit.cover,
      // Faces sit on the right of the illustration — keep them in frame.
      alignment: Alignment.centerRight,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => const ColoredBox(color: AppColors.peachSoft),
    );
  }

  Widget _copy(BuildContext context) {
    final sub = banner.subtitle;
    return Padding(
      padding: _copyPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          // No maxLines: the carousel is measured to fit the full copy.
          Text(banner.title, style: _title(context)),
          if (sub != null && sub.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(sub, style: _subtitle(context)),
          ],
          if (banner.hasAction) ...[
            const SizedBox(height: AppSpacing.sm),
            _Cta(label: _ctaLabel(banner), onTap: onAction),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        switch (layout) {
          case HeroBannerLayout.horizontal:
            return Stack(
              fit: StackFit.expand,
              children: [
                _photo(context, c.maxWidth),
                // Soft wash behind the copy only; the faces stay clear.
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        AppColors.peachTop,
                        AppColors.peachTop.withValues(alpha: 0),
                      ],
                      stops: const [0.3, 0.62],
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: SizedBox(
                    width: c.maxWidth * _horizontalCopy,
                    child: _copy(context),
                  ),
                ),
              ],
            );
          case HeroBannerLayout.compact:
            // Separate regions: copy on a solid panel, photo beside it.
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: (_compactCopy * 100).round(),
                  child: ColoredBox(
                    color: AppColors.peachTop,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: _copy(context),
                    ),
                  ),
                ),
                Expanded(
                  flex: ((1 - _compactCopy) * 100).round(),
                  child: _photo(context, c.maxWidth * (1 - _compactCopy)),
                ),
              ],
            );
          case HeroBannerLayout.stacked:
            return ColoredBox(
              color: AppColors.peachTop,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: c.maxWidth / _stackedPhotoAspect,
                    child: _photo(context, c.maxWidth),
                  ),
                  _copy(context),
                ],
              ),
            );
        }
      },
    );
  }
}

class _Cta extends StatelessWidget {
  const _Cta({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          key: const Key('hero-cta'),
          constraints: const BoxConstraints(minHeight: AppSpacing.minTouch),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: const BoxDecoration(
            gradient: AppGradients.brand,
            borderRadius: AppRadii.chipBorder,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Wraps — never «К покуп…».
              Flexible(child: Text(label, style: _cta(context))),
              const SizedBox(width: 4),
              const Icon(
                Icons.arrow_forward_rounded,
                color: AppColors.surface,
                size: 16,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// No image (or the image failed): soft text card with the full copy.
class _TextCard extends StatelessWidget {
  const _TextCard({required this.banner});

  final BannerItem banner;

  @override
  Widget build(BuildContext context) {
    final subtitle = banner.subtitle;
    return DecoratedBox(
      decoration: const BoxDecoration(color: AppColors.peachTop),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(banner.title, style: _title(context)),
                  if (subtitle != null && subtitle.isNotEmpty)
                    Text(subtitle, style: _subtitle(context)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.brandRed),
          ],
        ),
      ),
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.current});

  final int count;
  final int current;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    // Position is announced by the carousel itself («Баннер 1 из 4»).
    return ExcludeSemantics(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < count; i++)
            AnimatedContainer(
              duration: reduce
                  ? Duration.zero
                  : const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              width: i == current ? 18 : 6,
              height: 6,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(
                color: i == current
                    ? AppColors.brandRed
                    : AppColors.ink.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
        ],
      ),
    );
  }
}
