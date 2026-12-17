import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../services/bottom_bar_shadow_controller.dart';
import '../services/media_list_appearance_controller.dart';
import '../services/media_list_card_shadow_controller.dart';
import 'ai_glow_border.dart';
import 'ai_indexed_badge.dart';
import 'bottom_bar_shadow_studio.dart';
import 'media_card_geometry.dart';

/// Liste düzenindeki fotoğraf/video satırlarının ortak kart yüzeyi.
///
/// Köşe yarıçapı ve gölge, liste kartlarına özel denetleyicilerden gelir;
/// şerit/kart düzenindeki fotoğraf gölgesinden bağımsızdır. Yüzey,
/// kullanıcının seçtiği [MediaListCardAppearance] ayarına göre buzlu cam
/// (`BackdropFilter` + yarı saydam dolgu) ya da mat olarak çizilir. Opaklık
/// %0'a kadar indirilebilir.
class MediaListCardFrame extends StatelessWidget {
  const MediaListCardFrame({
    super.key,
    required this.isVideo,
    required this.selected,
    required this.busy,
    required this.accentColor,
    required this.child,
    this.surfaceColor,
  });

  final bool isVideo;
  final bool selected;

  /// AI işlemi sürüyorsa kenarda ışık halesi döner.
  final bool busy;
  final Color accentColor;

  /// Cam dolgusunun tonunu türeten taban renk; verilmezse tema yüzeyi.
  final Color? surfaceColor;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final shadowController = isVideo
        ? VideoListCardShadowController.instance
        : PhotoListCardShadowController.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([
        MediaListAppearanceController.instance,
        shadowController,
      ]),
      builder: (context, _) {
        final appearance = isVideo
            ? MediaListAppearanceController.instance.videoSettings
            : MediaListAppearanceController.instance.photoSettings;
        final shadow = PhotoShadowLimits.clamp(shadowController.settings);
        final opacity = appearance.opacity.clamp(0.0, 1.0).toDouble();
        // Mat görünümde tamamen saydam kartın gölgesi de görünmesin.
        final hideShadow = !appearance.frosted && opacity <= 0.001;
        final effectiveShadow = hideShadow
            ? shadow.copyWith(enabled: false)
            : shadow;

        final scheme = Theme.of(context).colorScheme;
        final base = surfaceColor ?? scheme.surface;
        final blended = selected
            ? Color.alphaBlend(accentColor.withValues(alpha: 0.16), base)
            : base;
        final borderColor = selected
            ? accentColor.withValues(alpha: 0.9)
            : scheme.onSurface.withValues(alpha: 0.16 * opacity);

        return PhotoShadowFrame(
          controller: shadowController,
          settings: effectiveShadow,
          childBuilder: (radius) {
            final decoration = BoxDecoration(
              color: blended.withValues(alpha: opacity),
              borderRadius: radius,
              border: opacity > 0.001 || selected
                  ? Border.all(color: borderColor, width: selected ? 1.6 : 1.0)
                  : null,
            );
            final surface = DecoratedBox(decoration: decoration, child: child);
            return AiGlowBorder(
              busy: busy,
              corners: radius,
              child: ClipRRect(
                borderRadius: radius,
                child: appearance.frosted
                    ? BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                        child: surface,
                      )
                    : surface,
              ),
            );
          },
        );
      },
    );
  }
}

/// Liste satırındaki fotoğraf/video küçük görseli.
///
/// Boyut ve köşe biçimi (keskin / yumuşak / daire) [MediaListCardAppearance]
/// ayarından fotoğraf/video için ayrı okunur. AI rozeti ve oynat simgesi
/// yuvarlatılmış görselin içinde (dolayısıyla liste dikdörtgeninin içinde)
/// kalacak şekilde köşe yarıçapına göre konumlanır.
class MediaListThumbnail extends StatelessWidget {
  const MediaListThumbnail({
    super.key,
    required this.isVideo,
    required this.selected,
    required this.accentColor,
    required this.showAi,
    required this.aiBusy,
    required this.child,
    this.showPlayBadge = false,
    this.onTap,
  });

  final bool isVideo;
  final bool selected;
  final Color accentColor;

  /// AI analizi var mı (ya da işlem sürüyor mu)?
  final bool showAi;
  final bool aiBusy;

  /// Köşe yarıçapına göre kırpılan görsel içeriği.
  final Widget child;

  /// Video küçük görselinde sağ altta oynat simgesi gösterilsin mi?
  final bool showPlayBadge;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: MediaListAppearanceController.instance,
      builder: (context, _) {
        final appearance = isVideo
            ? MediaListAppearanceController.instance.videoSettings
            : MediaListAppearanceController.instance.photoSettings;
        final size = appearance.thumbnailSize;
        final radius = appearance.thumbnailRadius;
        // Bindirme çapı: kompakt AI rozeti ≈ 19 px, oynat simgesi 22 px.
        final aiInset = mediaCircularOverlayInset(
          radius: radius,
          cardWidth: size,
          cardHeight: size,
          overlayDiameter: 20,
          margin: 3,
        );
        final playInset = mediaCircularOverlayInset(
          radius: radius,
          cardWidth: size,
          cardHeight: size,
          overlayDiameter: 23,
          margin: 3,
        );
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Stack(
              children: [
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(radius),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        child,
                        if (selected)
                          ColoredBox(
                            color: accentColor.withValues(alpha: 0.24),
                          ),
                      ],
                    ),
                  ),
                ),
                if (showPlayBadge)
                  Positioned(
                    right: playInset,
                    bottom: playInset,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 17,
                      ),
                    ),
                  ),
                if (showAi || aiBusy)
                  Positioned(
                    top: aiInset,
                    right: aiInset,
                    child: AiIndexedBadge(compact: true, busy: aiBusy),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
