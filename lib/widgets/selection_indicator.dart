import 'package:material_ui/material_ui.dart';

/// Tüm seçilebilir öğelerde (foto, ses, video, belge, konum, metin bölümü)
/// aynı seçim göstergesini çizer.
///
/// Seçili değilken boş halka, seçiliyken dolu daire + beyaz tik.
class SelectionIndicator extends StatelessWidget {
  const SelectionIndicator({
    super.key,
    required this.isSelected,
    this.accentColor,
    this.size = 30,
  });

  final bool isSelected;

  /// Seçiliyken kullanılacak renk. Verilmezse tema birincil rengi kullanılır.
  final Color? accentColor;

  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selectedColor = accentColor ?? theme.colorScheme.primary;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        // Seçili değilken artı yok; sadece boş daire. Hafif koyu zemin,
        // beyaz halka ile fotoğraf ve renkli not zeminlerinde de görünür.
        color: isSelected
            ? selectedColor
            : Colors.black.withValues(alpha: 0.28),
        shape: BoxShape.circle,
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.9),
          width: 1.6,
        ),
      ),
      child: isSelected
          ? Icon(
              Icons.check_rounded,
              color: Colors.white,
              size: size * 0.66,
            )
          : null,
    );
  }
}
