import 'package:material_ui/material_ui.dart';

/// Bir ekin AI analizi olduğunu gösterir.
///
/// Normalde tema renginde **dolu** bir rozet olarak (beyaz parıltı ikonuyla)
/// görünür; böylece fotoğraf/kart üzerinde kolayca fark edilir. [busy] `true`
/// iken nefes alır gibi büyüyüp küçülür, rengi kehribardan tema rengine döner
/// ve dışa doğru parlar.
class AiIndexedBadge extends StatefulWidget {
  final bool compact;
  final bool busy;

  const AiIndexedBadge({super.key, this.compact = false, this.busy = false});

  @override
  State<AiIndexedBadge> createState() => _AiIndexedBadgeState();
}

class _AiIndexedBadgeState extends State<AiIndexedBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    if (widget.busy) _controller.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(AiIndexedBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.busy && !oldWidget.busy) {
      _controller.repeat(reverse: true);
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
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final size = widget.compact ? 11.0 : 15.0;
    final padding = widget.compact ? 3.0 : 6.0;
    final label = widget.busy ? 'AI çalışıyor' : 'AI tarafından analiz edildi';

    return Tooltip(
      message: label,
      child: Semantics(
        label: label,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final pulse = widget.busy
                ? Curves.easeInOut.transform(_controller.value)
                : 0.0;
            // Çalışırken kehribar ↔ tema rengi arasında salınır; duruşta
            // doğrudan tema rengi kullanılır (belirgin, yüksek kontrast).
            final badgeColor = widget.busy
                ? Color.lerp(Colors.amber.shade600, accent, pulse)!
                : accent;
            return Transform.scale(
              scale: 1 + pulse * 0.20,
              child: Container(
                padding: EdgeInsets.all(padding),
                decoration: BoxDecoration(
                  color: badgeColor,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.45 + pulse * 0.35),
                    width: widget.compact ? 1.0 : 1.3,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: badgeColor.withValues(alpha: 0.45 + pulse * 0.35),
                      blurRadius: 6 + pulse * 9,
                      spreadRadius: 0.4 + pulse * 2.2,
                    ),
                    // Fotoğraf üzerinde kenarların kaybolmaması için koyu
                    // ince bir gölge.
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.28),
                      blurRadius: 3,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                child: Icon(
                  Icons.auto_awesome,
                  size: size,
                  color: Colors.white,
                  shadows: const [Shadow(color: Colors.black26, blurRadius: 2)],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
