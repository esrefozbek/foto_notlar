import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../services/ai_animation_controller.dart';

/// AI işlemi sürerken çocuğun kenarlarında hareketli bir ışık çizer.
///
/// [busy] `false` olduğunda hiçbir ek katman eklemez; yerleşimi değiştirmez.
/// Stil, hız, parlaklık ve renk [AiAnimationController] üzerinden gelir; stüdyo
/// önizlemesi gibi yerlerde [settings] ile geçici bir ayar verilebilir.
class AiGlowBorder extends StatefulWidget {
  final Widget child;
  final bool busy;
  final double borderRadius;

  /// Köşeler ayrı ayarlandığında (ör. fotoğraf kartı) kullanılır; verilirse
  /// [borderRadius] yerine bu geçerlidir.
  final BorderRadius? corners;

  /// Verilmezse uygulama genelindeki AI animasyon ayarı kullanılır.
  final AiAnimationSettings? settings;

  const AiGlowBorder({
    super.key,
    required this.child,
    required this.busy,
    this.borderRadius = 14,
    this.corners,
    this.settings,
  });

  @override
  State<AiGlowBorder> createState() => _AiGlowBorderState();
}

class _AiGlowBorderState extends State<AiGlowBorder>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AiAnimationSettings.balanced.duration,
  );

  @override
  void initState() {
    super.initState();
    if (widget.busy) _controller.repeat();
  }

  @override
  void didUpdateWidget(AiGlowBorder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.busy && !oldWidget.busy) {
      _controller.repeat();
    } else if (!widget.busy && oldWidget.busy) {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Hız değiştiğinde döngüyü yeni süreyle yeniden başlatır.
  ///
  /// `repeat` süreyi başlatma anında sabitlediği için yalnızca `duration`
  /// atamak yetmez; yeniden başlatma çizim sonrasına bırakılır.
  void _syncDuration(Duration duration) {
    if (_controller.duration == duration) return;
    _controller.duration = duration;
    if (!widget.busy) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.busy) return;
      _controller.repeat();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.busy) return widget.child;

    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: AiAnimationController.instance,
      builder: (context, _) {
        final resolved =
            widget.settings ?? AiAnimationController.instance.settings;
        _syncDuration(resolved.duration);
        final accent = resolved.colorValue == null
            ? scheme.primary
            : Color(resolved.colorValue!);
        final highlight = Color.lerp(accent, Colors.white, 0.55)!;
        final corners =
            widget.corners ?? BorderRadius.circular(widget.borderRadius);
        // Işık çizgisi ve arkasındaki bulanık hale çocuğun sınırlarının
        // dışına taşar (3.4 kat kalınlık + bulanıklık). Katman çocuğun
        // kutusuna hapsedilirse "duman" kenarda düz kesilir; bu yüzden
        // boyama alanı bu pay kadar büyütülür ve kırpma kapatılır.
        final pad = AiGlowGeometry.extent(resolved);
        return Stack(
          clipBehavior: Clip.none,
          children: [
            widget.child,
            Positioned(
              left: -pad,
              top: -pad,
              right: -pad,
              bottom: -pad,
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: AnimatedBuilder(
                    animation: _controller,
                    builder: (context, _) => CustomPaint(
                      painter: _AiGlowPainter(
                        progress: _controller.value,
                        corners: corners,
                        inset: pad,
                        strokeWidth: resolved.strokeWidth,
                        intensity: resolved.intensity,
                        style: resolved.style,
                        accent: accent,
                        highlight: highlight,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Işık katmanının çocuğun kutusunun dışına taştığı mesafe.
///
/// Şerit gibi kırpan bir kapsayıcı içinde kullanıldığında, kapsayıcının
/// bıraktığı nefes payı en az bu kadar olmalıdır; yoksa ışık kenarda düz
/// kesilir.
abstract final class AiGlowGeometry {
  /// Işığın kalınlık ve bulanıklık payı dahil toplam taşma mesafesi.
  static double extent(AiAnimationSettings settings) =>
      settings.strokeWidth * 2 + 28;
}

class _AiGlowPainter extends CustomPainter {
  final double progress;
  final BorderRadius corners;

  /// Tuvalin çocuk kutusundan dışa taşan payı; ışık bu payın ortasındaki
  /// gerçek çocuk sınırına çizilir.
  final double inset;
  final double strokeWidth;
  final double intensity;
  final AiAnimationStyle style;
  final Color accent;
  final Color highlight;

  const _AiGlowPainter({
    required this.progress,
    required this.corners,
    required this.inset,
    required this.strokeWidth,
    required this.intensity,
    required this.style,
    required this.accent,
    required this.highlight,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final rect = (Offset.zero & size).deflate(inset);
    if (rect.isEmpty) return;
    final borderRect = rect.deflate(strokeWidth / 2);
    if (borderRect.isEmpty) return;

    final rrect = corners.toRRect(borderRect);

    switch (style) {
      case AiAnimationStyle.edgeLight:
        _paintEdgeLight(canvas, rect, rrect);
      case AiAnimationStyle.shimmer:
        _paintShimmer(canvas, rect, rrect);
      case AiAnimationStyle.pulse:
        _paintPulse(canvas, rrect);
    }
  }

  /// Kenar boyunca dönen kuyruklu ışık.
  void _paintEdgeLight(Canvas canvas, Rect rect, RRect rrect) {
    // Işığın "komet" gibi görünmesi için saydam aralıklı renk durakları:
    // çoğu kenar sönük, küçük bir yay parlak.
    final shader = SweepGradient(
      colors: [
        accent.withValues(alpha: 0),
        accent.withValues(alpha: 0.05 * intensity),
        accent.withValues(alpha: 0.55 * intensity),
        highlight.withValues(alpha: 0.95 * intensity),
        accent.withValues(alpha: 0.55 * intensity),
        accent.withValues(alpha: 0.05 * intensity),
        accent.withValues(alpha: 0),
      ],
      stops: const [0.0, 0.55, 0.70, 0.82, 0.90, 0.97, 1.0],
      transform: GradientRotation(progress * 2 * math.pi),
    ).createShader(rect);

    // Arkadaki yumuşak parıltı.
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = shader
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth * 3.4
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );

    // Keskin ışık çizgisi.
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = shader
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth,
    );
  }

  /// Kartın üzerinden soldan sağa geçen parıltı bandı.
  void _paintShimmer(Canvas canvas, Rect rect, RRect rrect) {
    canvas.save();
    canvas.clipRRect(rrect);
    final bandWidth = rect.width * 0.45;
    final left = -bandWidth + progress * (rect.width + bandWidth * 2);
    final band = Rect.fromLTWH(left, 0, bandWidth, rect.height);
    canvas.drawRect(
      band,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            accent.withValues(alpha: 0),
            highlight.withValues(alpha: 0.30 * intensity),
            Colors.white.withValues(alpha: 0.42 * intensity),
            highlight.withValues(alpha: 0.30 * intensity),
            accent.withValues(alpha: 0),
          ],
          stops: const [0.0, 0.32, 0.5, 0.68, 1.0],
        ).createShader(band),
    );
    canvas.restore();

    // Bandın dışında da kartın sınırı okunabilsin diye ince kenar.
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = accent.withValues(alpha: 0.35 * intensity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.0, strokeWidth * 0.6),
    );
  }

  /// Kenarın nefes alır gibi parlayıp sönmesi.
  void _paintPulse(Canvas canvas, RRect rrect) {
    final wave = 0.5 - 0.5 * math.cos(progress * 2 * math.pi);
    final alpha = ((0.18 + 0.62 * wave) * intensity).clamp(0.0, 1.0);
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = accent.withValues(alpha: alpha * 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth * 3.2
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = accent.withValues(alpha: alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth,
    );
    // Zirvede beyazımsı bir çekirdek parıltı ekler.
    if (wave > 0.72) {
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = highlight.withValues(alpha: (wave - 0.72) * 1.4 * intensity)
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(0.8, strokeWidth * 0.45),
      );
    }
  }

  @override
  bool shouldRepaint(_AiGlowPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.corners != corners ||
      oldDelegate.inset != inset ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.intensity != intensity ||
      oldDelegate.style != style ||
      oldDelegate.accent != accent ||
      oldDelegate.highlight != highlight;
}
