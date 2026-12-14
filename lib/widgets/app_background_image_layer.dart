import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../services/app_background_service.dart';
import 'note_file_image.dart';

/// Uygulama arka planlarında ortak kadraj, yakınlaştırma ve okunabilirlik efektleri.
class AppBackgroundImageLayer extends StatelessWidget {
  const AppBackgroundImageLayer({
    super.key,
    required this.path,
    required this.settings,
  });

  final String path;
  final BackgroundDisplaySettings settings;

  @override
  Widget build(BuildContext context) {
    final fit = switch (settings.fit) {
      'contain' => BoxFit.contain,
      'fill' => BoxFit.fill,
      _ => BoxFit.cover,
    };
    final alignment = Alignment(
      settings.alignmentX.clamp(-1.0, 1.0).toDouble(),
      settings.alignmentY.clamp(-1.0, 1.0).toDouble(),
    );
    final opacity = settings.opacity.clamp(0.0, 1.0).toDouble();
    final blur = settings.blur.clamp(0.0, 12.0).toDouble();

    Widget image({
      required BoxFit imageFit,
      required Alignment imageAlignment,
      required double zoom,
      required double blurSigma,
    }) {
      Widget result = NoteFileImage(
        path: path,
        fit: imageFit,
        alignment: imageAlignment,
      );
      if (blurSigma > 0) {
        result = ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: result,
        );
      }
      if (zoom != 1) {
        result = Transform.scale(
          scale: zoom,
          alignment: imageAlignment,
          child: result,
        );
      }
      return Opacity(opacity: opacity, child: result);
    }

    final overlayOpacity = settings.overlayOpacity.clamp(0.0, 0.55).toDouble();
    final overlayColor = switch (settings.overlayMode) {
      'dark' => Colors.black,
      'light' => Colors.white,
      _ => null,
    };

    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (settings.fit == 'contain' && settings.blurredContainFill)
            Positioned.fill(
              child: image(
                imageFit: BoxFit.cover,
                imageAlignment: alignment,
                zoom: 1.08,
                blurSigma: 18,
              ),
            ),
          Positioned.fill(
            child: image(
              imageFit: fit,
              imageAlignment: alignment,
              zoom: settings.zoom.clamp(1.0, 3.0).toDouble(),
              blurSigma: blur,
            ),
          ),
          if (overlayColor != null && overlayOpacity > 0)
            Positioned.fill(
              child: ColoredBox(
                color: overlayColor.withValues(alpha: overlayOpacity),
              ),
            ),
        ],
      ),
    );
  }
}
