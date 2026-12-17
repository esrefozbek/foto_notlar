import 'package:material_ui/material_ui.dart';

import '../../../../widgets/glass_popup_menu.dart';

/// Fotoğraf kartlarının (şerit ve liste) ortak ⋮ işlem menüsü.
///
/// Menü öğeleri ve eylemleri tek yerde tutulur; böylece iki düzende de aynı
/// işlemler sunulur. [filled] şerit kartındaki koyu yuvarlak zemini, `false`
/// ise liste satırındaki sade ikon düğmesini kullanır.
class PhotoItemMenuButton extends StatelessWidget {
  const PhotoItemMenuButton({
    super.key,
    required this.hasNote,
    required this.hasAiAnalysis,
    required this.onEditNote,
    required this.onAppearance,
    required this.onRename,
    required this.onAi,
    required this.onAiReanalyze,
    required this.onShare,
    required this.onTransfer,
    required this.onDelete,
    this.menuTheme,
    this.filled = false,
    this.scale = 1.0,
    this.iconColor,
  });

  final bool hasNote;
  final bool hasAiAnalysis;
  final VoidCallback onEditNote;
  final VoidCallback onAppearance;
  final VoidCallback onRename;
  final VoidCallback onAi;
  final VoidCallback onAiReanalyze;
  final VoidCallback onShare;
  final VoidCallback onTransfer;
  final VoidCallback onDelete;

  /// Menü içeriğinin not sayfasının özel metin renginden etkilenmemesi için
  /// uygulamanın temel teması.
  final ThemeData? menuTheme;
  final bool filled;
  final double scale;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final button = GlassPopupMenuButton<String>(
      tooltip: 'Fotoğraf işlemleri',
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      clipBehavior: Clip.antiAlias,
      icon: filled
          ? null
          : Icon(
              Icons.more_vert_rounded,
              size: 20,
              color:
                  iconColor ?? Theme.of(context).colorScheme.onSurfaceVariant,
            ),
      onSelected: (value) {
        switch (value) {
          case 'note':
            onEditNote();
          case 'appearance':
            onAppearance();
          case 'rename':
            onRename();
          case 'ai':
            onAi();
          case 'ai_reanalyze':
            onAiReanalyze();
          case 'share':
            onShare();
          case 'transfer':
            onTransfer();
          case 'delete':
            onDelete();
        }
      },
      itemBuilder: (ctx) {
        final errorColor = Theme.of(ctx).colorScheme.error;
        return [
          PopupMenuItem(
            value: 'note',
            child: ListTile(
              leading: Icon(
                hasNote ? Icons.sticky_note_2_rounded : Icons.notes_rounded,
              ),
              title: Text(
                hasNote ? 'Fotoğraf metnini düzenle' : 'Fotoğraf metni ekle',
              ),
              contentPadding: EdgeInsets.zero,
            ),
          ),
          const PopupMenuItem(
            value: 'appearance',
            child: ListTile(
              leading: Icon(Icons.photo_size_select_actual_outlined),
              title: Text('Görünüm'),
              contentPadding: EdgeInsets.zero,
            ),
          ),
          const PopupMenuItem(
            value: 'rename',
            child: ListTile(
              leading: Icon(Icons.edit_outlined),
              title: Text('Yeniden Adlandır'),
              contentPadding: EdgeInsets.zero,
            ),
          ),
          PopupMenuItem(
            value: 'ai',
            child: ListTile(
              leading: Icon(
                hasAiAnalysis
                    ? Icons.auto_awesome
                    : Icons.auto_awesome_outlined,
              ),
              title: Text(
                hasAiAnalysis ? 'AI sonucunu göster' : 'AI ile incele',
              ),
              contentPadding: EdgeInsets.zero,
            ),
          ),
          if (hasAiAnalysis)
            const PopupMenuItem(
              value: 'ai_reanalyze',
              child: ListTile(
                leading: Icon(Icons.refresh_rounded),
                title: Text('AI ile yeniden incele'),
                contentPadding: EdgeInsets.zero,
              ),
            ),
          const PopupMenuItem(
            value: 'share',
            child: ListTile(
              leading: Icon(Icons.share_outlined),
              title: Text('Paylaş'),
              contentPadding: EdgeInsets.zero,
            ),
          ),
          const PopupMenuItem(
            value: 'transfer',
            child: ListTile(
              leading: Icon(Icons.drive_file_move_outlined),
              title: Text('Başka Nota Aktar'),
              contentPadding: EdgeInsets.zero,
            ),
          ),
          PopupMenuItem(
            value: 'delete',
            child: ListTile(
              leading: Icon(Icons.delete_outline_rounded, color: errorColor),
              title: Text('Sil', style: TextStyle(color: errorColor)),
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ];
      },
      child: filled
          ? Container(
              width: 30 * scale,
              height: 30 * scale,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.6),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(
                Icons.more_vert_rounded,
                color: Colors.white,
                size: 18 * scale,
              ),
            )
          : null,
    );
    return menuTheme == null ? button : Theme(data: menuTheme!, child: button);
  }
}
