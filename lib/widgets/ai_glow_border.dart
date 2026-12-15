import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// AI işlemi sürerken çocuğun kenarlarında dönen bir ışık halkası çizer.
///
/// [busy] `false` olduğunda hiçbir ek katman eklemez; yerleşimi değiştirmez.
/// Işık, yuvarlatılmış dikdörtgenin kenarı boyunca saat yönünde döner ve
/// arkasında yumuşak bir parıltı bırakır.
class AiGlowBorder extends StatefulWidget {
  final Widget child;
  final bool busy;
  final double borderRadius;
  final double strokeWidth;

  const AiGlowBorder({
    super.key,
    required this.child,
    required this.busy,
    this.borderRadius = 14,
    this.strokeWidth = 2.2,
  });

  @override
  State<AiGlowBorder> createState() => _AiGlowBorderState();
}

class _AiGlowBorderState extends State<AiGlowBorder>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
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

  @override
  Widget build(BuildContext context) {
    if (!widget.busy) return widget.child;

    final scheme = Theme.of(context).colorScheme;
    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) => CustomPaint(
                  painter: _AiGlowPainter(
                    progress: _controller.value,
                    radius: widget.borderRadius,
                    strokeWidth: widget.strokeWidth,
                    accent: scheme.primary,
                    highlight: Colors.amber.shade300,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _AiGlowPainter extends CustomPainter {
  final double progress;
  final double radius;
  final double strokeWidth;
  final Color accent;
  final Color highlight;

  const _AiGlowPainter({
    required this.progress,
    required this.radius,
    required this.strokeWidth,
    required this.accent,
    required this.highlight,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final rect = Offset.zero & size;
    final borderRect = rect.deflate(strokeWidth / 2);
    if (borderRect.isEmpty) return;

    final rrect = RRect.fromRectAndRadius(borderRect, Radius.circular(radius));

    // Işığın kuyruklu bir "komet" gibi görünmesi için saydam aralıklı
    // renk durakları: çoğu kenar sönük, küçük bir yay parlak.
    final shader = SweepGradient(
      colors: [
        accent.withValues(alpha: 0),
        accent.withValues(alpha: 0.05),
        accent.withValues(alpha: 0.55),
        highlight.withValues(alpha: 0.95),
        accent.withValues(alpha: 0.55),
        accent.withValues(alpha: 0.05),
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

  @override
  bool shouldRepaint(_AiGlowPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.radius != radius ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.accent != accent ||
      oldDelegate.highlight != highlight;
}
