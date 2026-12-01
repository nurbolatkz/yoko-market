import 'package:flutter/material.dart';

import '../../models/banner_item.dart';
import '../../theme/app_theme.dart';
import '../../utils/app_image.dart';
import '../ui/skeleton.dart';

/// Banner proportions on Home. Backend banners are 1942×809 (≈2.4:1), so a
/// ready banner fits exactly and its baked-in text is never cropped.
const double kHeroBannerAspect = 2.4;

/// Home hero carousel (YO market design).
///
/// Two image formats, decided by [BannerItem.imageKind]:
/// - **ready** — the image already contains the text: shown whole
///   (`BoxFit.contain`), Flutter adds no text on top;
/// - **illustration** — an image without text: Flutter draws title, subtitle
///   and — only when the banner has a working action — a CTA in the free
///   left area, away from the faces on the right.
/// A banner without an image becomes a compact text card, never a large
/// empty fill.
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
    final allTextOnly = banners.every((b) => b.imageUrl == null);
    final reduce = MediaQuery.disableAnimationsOf(context);
    return LayoutBuilder(
      builder: (context, c) {
        // Ready banners keep the image's own proportions (text baked in,
        // never cropped). Illustration banners draw their copy in Flutter,
        // so they are at least as tall as that copy needs at the current
        // width and text size — nothing is clipped at 320 pt or 2× text.
        final imageHeight = c.maxWidth / kHeroBannerAspect;
        final height = allTextOnly
            ? _textCardHeight(context)
            : banners.any((b) => b.isIllustration && b.imageUrl != null)
            ? (imageHeight > _copyHeight(context, c.maxWidth)
                  ? imageHeight
                  : _copyHeight(context, c.maxWidth))
            : imageHeight;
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
                  controller: _ctrl,
                  itemCount: banners.length,
                  onPageChanged: (i) => setState(() => _current = i),
                  itemBuilder: (context, i) => Padding(
                    padding: EdgeInsets.only(
                      right: i < banners.length - 1 ? AppSpacing.sm : 0,
                    ),
                    child: _HeroCard(
                      banner: banners[i],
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

  double _textCardHeight(BuildContext context) =>
      96 + (MediaQuery.textScalerOf(context).scale(16) - 16) * 3;

  /// Height the Flutter-drawn copy of an illustration banner needs:
  /// padding + title (2–3 lines) + subtitle + 44 pt CTA, at the current
  /// text size and the copy column width (56 % of the card).
  double _copyHeight(BuildContext context, double width) {
    final t = MediaQuery.textScalerOf(context);
    final copyWidth = width * _copyFactor(context);
    final titleLines = copyWidth < 190 || t.scale(20) > 26 ? 3 : 2;
    final title = t.scale(_titleSize) * 1.15 * titleLines;
    final subtitle = t.scale(_subtitleSize) * 1.25 * (t.scale(10) > 13 ? 1 : 2);
    final ctaText = t.scale(_ctaSize) * 1.25 * (t.scale(10) > 15 ? 2 : 1);
    final cta = ctaText + 16 < AppSpacing.minTouch
        ? AppSpacing.minTouch
        : ctaText + 16;
    return 2 * AppSpacing.md + title + 4 + subtitle + AppSpacing.sm + cta;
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

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.banner,
    required this.onOpen,
    required this.onAction,
  });

  final BannerItem banner;
  final VoidCallback onOpen;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final url = banner.imageUrl;
    final Widget child;
    if (url == null) {
      child = _TextCard(banner: banner);
    } else if (banner.isIllustration) {
      child = _IllustrationCard(banner: banner, url: url, onAction: onAction);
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

/// Image without text: Flutter draws the copy on the left free area.
class _IllustrationCard extends StatelessWidget {
  const _IllustrationCard({
    required this.banner,
    required this.url,
    required this.onAction,
  });

  final BannerItem banner;
  final String url;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final subtitle = banner.subtitle;
    final largeText = MediaQuery.textScalerOf(context).scale(10) > 13;
    return LayoutBuilder(
      builder: (context, c) {
        final px = (c.maxWidth * MediaQuery.devicePixelRatioOf(context))
            .ceil()
            .clamp(600, 2048);
        return Stack(
          fit: StackFit.expand,
          children: [
            Image(
              image: appImageProviderSized(url, px),
              fit: BoxFit.cover,
              // Faces sit on the right of the illustration — keep them.
              alignment: Alignment.centerRight,
              errorBuilder: (_, _, _) =>
                  const ColoredBox(color: AppColors.peachSoft),
            ),
            // Soft wash behind the copy only; the right side stays clear.
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppColors.peachTop,
                    AppColors.peachTop.withValues(alpha: 0),
                  ],
                  // Wider wash when the copy column widens at large text sizes.
                  stops: _copyFactor(context) > 0.6
                      ? const [0.55, 0.95]
                      : const [0.25, 0.62],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
              ),
              child: FractionallySizedBox(
                widthFactor: _copyFactor(context),
                alignment: Alignment.centerLeft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        banner.title,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.ink,
                          fontSize: _titleSize,
                          height: 1.15,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                    if (subtitle != null && subtitle.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        maxLines: largeText ? 1 : 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.ink,
                          fontSize: _subtitleSize,
                          height: 1.25,
                        ),
                      ),
                    ],
                    if (banner.hasAction) ...[
                      const SizedBox(height: AppSpacing.sm),
                      _Cta(
                        label: banner.actionLabel?.isNotEmpty == true
                            ? banner.actionLabel!
                            : (banner.actionType == 'product'
                                  ? 'Смотреть товар'
                                  : 'К покупкам'),
                        onTap: onAction,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        );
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
          constraints: const BoxConstraints(minHeight: AppSpacing.minTouch),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: const BoxDecoration(
            gradient: AppGradients.brand,
            borderRadius: AppRadii.chipBorder,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                // Wraps instead of «К покуп…» at large text sizes.
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.surface,
                    fontSize: _ctaSize,
                    height: 1.25,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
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

/// No image (or the image failed): compact soft card, never a large fill.
class _TextCard extends StatelessWidget {
  const _TextCard({required this.banner});

  final BannerItem banner;

  @override
  Widget build(BuildContext context) {
    final subtitle = banner.subtitle;
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.surface, AppColors.peachSoft],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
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
                  Text(
                    banner.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.ink,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (subtitle != null && subtitle.isNotEmpty)
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.navyMuted,
                        fontSize: 13,
                      ),
                    ),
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

const double _titleSize = 20;
const double _subtitleSize = 13;
const double _ctaSize = 15;

/// Width share of the Flutter-drawn copy on an illustration banner: 56 %
/// (faces stay clear on the right); 80 % at large text sizes, so the title
/// and the button are not cut to «К покуп…».
double _copyFactor(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(10) > 13 ? 0.8 : 0.56;
