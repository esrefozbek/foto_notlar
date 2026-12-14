import 'package:material_ui/material_ui.dart';

class AiIndexedBadge extends StatelessWidget {
  const AiIndexedBadge({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label: 'AI ile incelendi',
      child: Tooltip(
        message: 'AI ile incelendi',
        child: Container(
          width: compact ? 18 : null,
          height: compact ? 18 : null,
          padding: compact
              ? EdgeInsets.zero
              : const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
          decoration: BoxDecoration(
            color: colors.primary,
            borderRadius: BorderRadius.circular(compact ? 10 : 14),
            border: Border.all(
              color: colors.onPrimary.withValues(alpha: 0.7),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.28),
                blurRadius: 4,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: compact
              ? Icon(Icons.auto_awesome_rounded, size: 11, color: colors.onPrimary)
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.auto_awesome_rounded, size: 12, color: colors.onPrimary),
                    const SizedBox(width: 3),
                    Text(
                      'AI',
                      style: TextStyle(
                        color: colors.onPrimary,
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        height: 1,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
