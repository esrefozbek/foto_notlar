import 'package:material_ui/material_ui.dart';

import '../models/note.dart';
import '../services/document_service.dart';
import 'selection_indicator.dart';
import 'ai_indexed_badge.dart';
import 'ai_glow_border.dart';
import 'glass_popup_menu.dart';
import 'rename_item_dialog.dart';

class DocumentListWidget extends StatelessWidget {
  final List<DocumentItem> documents;
  final Function(int index) onDelete;
  final Function(int index, String newName)? onRename;
  final Function(int index)? onTransfer;
  final Function(int index)? onShare;
  final Color? accentColor;
  final bool selectionMode;
  final Set<String> selectedIds;
  final ValueChanged<int>? onItemLongPress;
  final ValueChanged<int>? onSelectionTap;
  final ValueChanged<int>? onAiAction;
  final ValueChanged<int>? onAiReanalyze;
  final Set<String> aiIndexedIds;

  /// AI isteği şu anda bu öğeler için çalışıyor; kenarlarında ışık döner.
  final Set<String> aiBusyIds;

  const DocumentListWidget({
    super.key,
    required this.documents,
    required this.onDelete,
    this.onRename,
    this.onTransfer,
    this.onShare,
    this.accentColor,
    this.selectionMode = false,
    this.selectedIds = const {},
    this.onItemLongPress,
    this.onSelectionTap,
    this.onAiAction,
    this.onAiReanalyze,
    this.aiIndexedIds = const {},
    this.aiBusyIds = const {},
  });

  Color _getExtensionColor(String ext) {
    switch (ext.toLowerCase()) {
      case 'pdf':
        return Colors.red.shade700;
      case 'xlsx':
      case 'xls':
      case 'csv':
        return Colors.green.shade700;
      case 'docx':
      case 'doc':
        return Colors.blue.shade700;
      case 'txt':
      case 'rtf':
        return Colors.blueGrey;
      case 'pptx':
      case 'ppt':
        return Colors.deepOrange;
      default:
        return Colors.purple.shade700;
    }
  }

  IconData _getExtensionIcon(String ext) {
    switch (ext.toLowerCase()) {
      case 'pdf':
        return Icons.picture_as_pdf_rounded;
      case 'xlsx':
      case 'xls':
      case 'csv':
        return Icons.table_chart_rounded;
      case 'docx':
      case 'doc':
        return Icons.description_rounded;
      case 'txt':
      case 'rtf':
        return Icons.text_snippet_rounded;
      default:
        return Icons.insert_drive_file_rounded;
    }
  }

  Future<void> _showRenameDialog(BuildContext context, int index) async {
    final newName = await showRenameItemDialog(
      context: context,
      title: 'Belge Adını Değiştir',
      labelText: 'Belge Adı',
      initialValue: documents[index].name,
    );
    if (newName != null) onRename?.call(index, newName);
  }

  @override
  Widget build(BuildContext context) {
    if (documents.isEmpty) return const SizedBox.shrink();

    final color = accentColor ?? Theme.of(context).colorScheme.primary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.attach_file_rounded, size: 18, color: color),
            const SizedBox(width: 6),
            Text(
              'Ekli Belgeler & Dosyalar (${documents.length})',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: documents.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final doc = documents[index];
            final isSelected = selectedIds.contains(doc.id);
            final aiBusy = aiBusyIds.contains(doc.id);
            final extColor = _getExtensionColor(doc.extension);
            final extIcon = _getExtensionIcon(doc.extension);

            return InkWell(
              onLongPress: onItemLongPress == null
                  ? null
                  : () => onItemLongPress!(index),
              onTap: selectionMode
                  ? () => onSelectionTap?.call(index)
                  : () async {
                      final err = await DocumentService.openDocument(doc);
                      if (err != null && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Dosya açılamadı: $err')),
                        );
                      }
                    },
              borderRadius: BorderRadius.circular(14),
              child: AiGlowBorder(
                busy: aiBusy,
                borderRadius: 14,
                child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? color.withValues(alpha: 0.1)
                      : extColor.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isSelected ? color : extColor.withValues(alpha: 0.3),
                    width: isSelected ? 2 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    // Dosya Türü Rozeti
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: isSelected ? color : extColor,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Stack(clipBehavior: Clip.none, children: [Icon(
                        isSelected ? Icons.check_rounded : extIcon,
                        color: Colors.white,
                        size: 22,
                      ),
                        if (aiIndexedIds.contains(doc.id) || aiBusy)
                          Positioned(
                            top: -4,
                            right: -4,
                            child: AiIndexedBadge(
                              compact: true,
                              busy: aiBusy,
                            ),
                          ),
                      ])
                    ),
                    const SizedBox(width: 12),

                    // Dosya Adı ve Boyutu
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            doc.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: extColor.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  doc.extension.toUpperCase(),
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurface,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                doc.formattedSize,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    // Menü (⋮)
                    if (selectionMode)
                      SelectionIndicator(
                        isSelected: isSelected,
                        accentColor: color,
                      )
                    else
                      GlassPopupMenuButton<String>(
                        icon: Icon(
                          Icons.more_vert,
                          size: 20,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        onSelected: (val) async {
                          if (val == 'rename') {
                            await _showRenameDialog(context, index);
                          } else if (val == 'open') {
                            final err = await DocumentService.openDocument(doc);
                            if (err != null && context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Dosya açılamadı: $err'),
                                ),
                              );
                            }
                          } else if (val == 'transfer') {
                            onTransfer?.call(index);
                          } else if (val == 'share') {
                            onShare?.call(index);
                          } else if (val == 'ai') {
                            onAiAction?.call(index);
                          } else if (val == 'ai_reanalyze') {
                            onAiReanalyze?.call(index);
                          } else if (val == 'delete') {
                            onDelete(index);
                          }
                        },
                        itemBuilder: (ctx) => [
                          const PopupMenuItem(
                            value: 'open',
                            child: Row(
                              children: [
                                Icon(Icons.open_in_new_rounded, size: 18),
                                SizedBox(width: 8),
                                Text('Aç'),
                              ],
                            ),
                          ),
                          if (onRename != null)
                            const PopupMenuItem(
                              value: 'rename',
                              child: Row(
                                children: [
                                  Icon(Icons.edit_outlined, size: 18),
                                  SizedBox(width: 8),
                                  Text('Yeniden Adlandır'),
                                ],
                              ),
                            ),
                          if (onShare != null)
                            const PopupMenuItem(
                              value: 'share',
                              child: Row(
                                children: [
                                  Icon(Icons.share_outlined, size: 18),
                                  SizedBox(width: 8),
                                  Text('Paylaş'),
                                ],
                              ),
                            ),
                          if (onTransfer != null)
                            const PopupMenuItem(
                              value: 'transfer',
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.drive_file_move_outlined,
                                    size: 18,
                                  ),
                                  SizedBox(width: 8),
                                  Text('Başka Nota Kopyala / Taşı'),
                                ],
                              ),
                            ),
                          if (onAiAction != null)
                            PopupMenuItem(
                              value: 'ai',
                              child: Row(
                                children: [
                                  Icon(
                                    aiIndexedIds.contains(doc.id)
                                        ? Icons.auto_awesome
                                        : Icons.auto_awesome_outlined,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    aiIndexedIds.contains(doc.id)
                                        ? 'AI sonucunu göster'
                                        : 'AI ile incele',
                                  ),
                                ],
                              ),
                            ),
                          if (onAiReanalyze != null && aiIndexedIds.contains(doc.id))
                            const PopupMenuItem(
                              value: 'ai_reanalyze',
                              child: Row(
                                children: [
                                  Icon(Icons.refresh_rounded, size: 18),
                                  SizedBox(width: 8),
                                  Text('AI ile yeniden incele'),
                                ],
                              ),
                            ),
                          const PopupMenuItem(
                            value: 'delete',
                            child: Row(
                              children: [
                                Icon(
                                  Icons.delete_outline,
                                  size: 18,
                                  color: Colors.redAccent,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  'Sil',
                                  style: TextStyle(color: Colors.redAccent),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              ),
            );
          },
        ),
      ],
    );
  }
}
