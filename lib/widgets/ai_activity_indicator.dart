import 'dart:ui';

import 'package:material_ui/material_ui.dart';

/// A small corner indicator that softly pulses while AI work is active.
class AiActivityIndicator extends StatefulWidget {
  const AiActivityIndicator({super.key, this.label = 'AI çalışıyor'});

  /// Rozet üzerinde yazan metin (ör. `AI yeniden çalışıyor`).
  final String label;

  @override
  State<AiActivityIndicator> createState() => _AiActivityIndicatorState();
}

class _AiActivityIndicatorState extends State<AiActivityIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = Colors.amber.shade700;
    return Semantics(
      liveRegion: true,
      label: widget.label,
      child: Tooltip(
        message: widget.label,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final pulse = Curves.easeInOut.transform(_controller.value);
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface.withValues(alpha: 0.78),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: accent.withValues(alpha: 0.24 + pulse * 0.24),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: accent.withValues(alpha: 0.12 + pulse * 0.20),
                        blurRadius: 7 + pulse * 9,
                        spreadRadius: pulse * 1.5,
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Transform.scale(
                        scale: 0.92 + pulse * 0.12,
                        child: Icon(
                          Icons.auto_awesome_rounded,
                          size: 18,
                          color: accent.withValues(alpha: 0.68 + pulse * 0.32),
                        ),
                      ),
                      const SizedBox(width: 7),
                      Text(
                        widget.label,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
