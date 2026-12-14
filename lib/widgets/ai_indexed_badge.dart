import 'package:material_ui/material_ui.dart';

/// Indicates that an attachment has an AI analysis available.
class AiIndexedBadge extends StatelessWidget {
  final bool compact;

  const AiIndexedBadge({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    const label = 'AI tarafından analiz edildi';
    final size = compact ? 11.0 : 15.0;
    final padding = compact ? 3.0 : 6.0;

    return Tooltip(
      message: label,
      child: Semantics(
        label: label,
        child: Container(
          padding: EdgeInsets.all(padding),
          decoration: BoxDecoration(
            color: Colors.deepPurple,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 1),
          ),
          child: Icon(
            Icons.auto_awesome,
            size: size,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}
