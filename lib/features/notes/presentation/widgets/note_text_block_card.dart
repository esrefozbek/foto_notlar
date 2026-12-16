import 'package:flutter_markdown_plus/flutter_markdown_plus.dart' as markdown;
import 'package:material_ui/material_ui.dart';

import '../../../../widgets/glass_popup_menu.dart';
import '../../domain/entities/note.dart';
import 'note_font_picker.dart';

class NoteTextBlockCard extends StatelessWidget {
  const NoteTextBlockCard({
    super.key,
    this.cardKey,
    required this.block,
    required this.index,
    required this.totalBlocks,
    required this.appTheme,
    required this.titleController,
    required this.contentController,
    required this.contentFocusNode,
    required this.isPreview,
    required this.isReordering,
    required this.isSelecting,
    required this.isSelected,
    required this.allBlocksSelected,
    required this.isHighlighted,
    required this.isTranscribingThisBlock,
    required this.selectionIndicator,
    required this.onActivateEditing,
    required this.onToggleSpeechTranscription,
    required this.onBeginSelection,
    required this.onToggleSelection,
    required this.onMenuAction,
  });

  final Key? cardKey;
  final NoteTextBlock block;
  final int index;
  final int totalBlocks;
  final ThemeData appTheme;
  final TextEditingController titleController;
  final TextEditingController contentController;
  final FocusNode? contentFocusNode;
  final bool isPreview;
  final bool isReordering;
  final bool isSelecting;
  final bool isSelected;
  final bool allBlocksSelected;
  final bool isHighlighted;
  final bool isTranscribingThisBlock;
  final Widget selectionIndicator;
  final VoidCallback onActivateEditing;
  final VoidCallback onToggleSpeechTranscription;
  final VoidCallback onBeginSelection;
  final VoidCallback onToggleSelection;
  final ValueChanged<String> onMenuAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bodyStyle = noteStyleForFont(
      block.textFontFamily,
      base: TextStyle(
        color: Color(block.textColorValue),
        fontSize: block.fontSize,
        height: 1.55,
      ),
    );
    final titleStyle = noteStyleForFont(
      block.titleFontFamily,
      base: TextStyle(
        color: Color(block.titleColorValue),
        fontSize: block.titleFontSize,
        fontWeight: FontWeight.w700,
      ),
    );

    final content = Column(
      key: ValueKey(block.id),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (isReordering)
                    MouseRegion(
                      cursor: SystemMouseCursors.grab,
                      child: Draggable<int>(
                        data: index,
                        feedback: Material(
                          elevation: 4,
                          borderRadius: BorderRadius.circular(10),
                          color: theme.colorScheme.surface,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.drag_indicator_rounded,
                                  color: theme.colorScheme.primary,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 240,
                                  ),
                                  child: Text(
                                    titleController.text.trim().isEmpty
                                        ? 'Bölüm başlığı'
                                        : titleController.text.trim(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: titleStyle,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        childWhenDragging: Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: SizedBox(
                            width: 36,
                            height: 36,
                            child: Icon(
                              Icons.drag_indicator_rounded,
                              color: theme.colorScheme.onSurfaceVariant
                                  .withValues(alpha: 0.35),
                            ),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: SizedBox(
                            width: 36,
                            height: 36,
                            child: Icon(
                              Icons.drag_indicator_rounded,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  Expanded(
                    child: isPreview
                        ? GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: onActivateEditing,
                            child: titleController.text.trim().isEmpty
                                ? Text(
                                    'Bölüm başlığı',
                                    style: titleStyle.copyWith(
                                      color: titleStyle.color?.withValues(
                                        alpha: 0.72,
                                      ),
                                    ),
                                  )
                                : markdown.MarkdownBody(
                                    data: titleController.text,
                                    styleSheet: markdown.MarkdownStyleSheet(
                                      p: titleStyle,
                                      h1: titleStyle,
                                      h2: titleStyle,
                                      h3: titleStyle,
                                      strong: titleStyle.copyWith(
                                        fontWeight: FontWeight.w900,
                                      ),
                                      em: titleStyle.copyWith(
                                        fontStyle: FontStyle.italic,
                                      ),
                                    ),
                                  ),
                          )
                        : TextField(
                            controller: titleController,
                            onChanged: (value) => block.title = value,
                            style: titleStyle,
                            decoration: InputDecoration(
                              hintText: 'Bölüm başlığı',
                              hintStyle: titleStyle.copyWith(
                                color: titleStyle.color?.withValues(
                                  alpha: 0.72,
                                ),
                              ),
                              filled: false,
                              fillColor: Colors.transparent,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              disabledBorder: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                  ),
                  if (!isSelecting)
                    Theme(
                      data: appTheme,
                      child: GlassPopupMenuButton<String>(
                        tooltip: 'Bölüm işlemleri',
                        icon: Icon(
                          Icons.more_vert_rounded,
                          color: theme.colorScheme.onSurface,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        clipBehavior: Clip.antiAlias,
                        onSelected: onMenuAction,
                        itemBuilder: (context) => [
                          const PopupMenuItem(
                            value: 'select',
                            child: ListTile(
                              leading: Icon(Icons.checklist_rounded),
                              title: Text('Seç'),
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                          const PopupMenuItem(
                            value: 'style',
                            child: ListTile(
                              leading: Icon(Icons.tune_rounded),
                              title: Text('Yazı görünümü'),
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                          if (!isPreview)
                            const PopupMenuItem(
                              value: 'preview',
                              child: ListTile(
                                leading: Icon(Icons.visibility_outlined),
                                title: Text('Önizleme'),
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                          PopupMenuItem(
                            value: isReordering ? 'finishReorder' : 'reorder',
                            child: ListTile(
                              leading: const Icon(Icons.drag_indicator_rounded),
                              title: Text(
                                isReordering
                                    ? 'Sıralamayı bitir'
                                    : 'Sırayı değiştir',
                              ),
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                          PopupMenuItem(
                            value: 'delete',
                            child: ListTile(
                              leading: Icon(
                                Icons.delete_outline_rounded,
                                color: theme.colorScheme.error,
                              ),
                              title: Text(
                                'Bölümü sil',
                                style: TextStyle(
                                  color: theme.colorScheme.error,
                                ),
                              ),
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                          if (titleController.text.trim().isNotEmpty ||
                              contentController.text.trim().isNotEmpty)
                            const PopupMenuItem(
                              value: 'share',
                              child: ListTile(
                                leading: Icon(Icons.share_outlined),
                                title: Text('Paylaş'),
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                          if (titleController.text.trim().isNotEmpty ||
                              contentController.text.trim().isNotEmpty)
                            const PopupMenuItem(
                              value: 'transfer',
                              child: ListTile(
                                leading: Icon(Icons.drive_file_move_outlined),
                                title: Text('Alt notu kopyala / taşı'),
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
              if (isPreview)
                contentController.text.trim().isEmpty
                    ? Text(
                        'Önizlenecek Markdown metni yok.',
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      )
                    : GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: onActivateEditing,
                        child: markdown.MarkdownBody(
                          data: contentController.text,
                          styleSheet: markdown.MarkdownStyleSheet(
                            p: bodyStyle,
                            h1: bodyStyle.copyWith(
                              fontSize: block.fontSize * 1.7,
                            ),
                            h2: bodyStyle.copyWith(
                              fontSize: block.fontSize * 1.45,
                            ),
                            h3: bodyStyle.copyWith(
                              fontSize: block.fontSize * 1.2,
                            ),
                            blockquote: bodyStyle,
                            listBullet: bodyStyle,
                            strong: bodyStyle.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                            code: bodyStyle.copyWith(
                              backgroundColor:
                                  theme.colorScheme.surfaceContainerHighest,
                            ),
                          ),
                        ),
                      )
              else
                TextField(
                  controller: contentController,
                  focusNode: contentFocusNode,
                  onChanged: (value) => block.content = value,
                  minLines: 3,
                  maxLines: null,
                  style: bodyStyle,
                  decoration: InputDecoration(
                    hintText: 'Markdown destekli metninizi yazın…',
                    filled: false,
                    fillColor: Colors.transparent,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    isDense: true,
                    suffixIcon: IconButton(
                      tooltip: isTranscribingThisBlock
                          ? 'Dinlemeyi durdur'
                          : 'Konuşmayı yazıya çevir',
                      color: isTranscribingThisBlock
                          ? theme.colorScheme.error
                          : theme.colorScheme.primary,
                      icon: Icon(
                        isTranscribingThisBlock
                            ? Icons.stop_circle_outlined
                            : Icons.mic_none_rounded,
                      ),
                      onPressed: onToggleSpeechTranscription,
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (index < totalBlocks - 1)
          Divider(
            height: 1,
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.35),
          ),
      ],
    );

    if (isSelecting) {
      final hideOwnBorder = isSelected && allBlocksSelected;
      return Container(
        key: ValueKey('text-block-selection-${block.id}'),
        margin: const EdgeInsets.symmetric(vertical: 2),
        decoration: BoxDecoration(
          color: isSelected
              ? theme.colorScheme.primary.withValues(alpha: 0.08)
              : null,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: hideOwnBorder
                ? Colors.transparent
                : isSelected
                ? theme.colorScheme.primary
                : theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
            width: isSelected ? 1.6 : 1,
          ),
        ),
        child: Stack(
          children: [
            AbsorbPointer(child: content),
            Positioned.fill(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: onToggleSelection,
                ),
              ),
            ),
            Positioned(top: 6, right: 6, child: selectionIndicator),
          ],
        ),
      );
    }

    if (isReordering) return content;

    return Container(
      key: cardKey,
      decoration: isHighlighted
          ? BoxDecoration(
              color: Colors.amber.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.amber, width: 1.6),
            )
          : null,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onLongPress: onBeginSelection,
        child: content,
      ),
    );
  }
}
