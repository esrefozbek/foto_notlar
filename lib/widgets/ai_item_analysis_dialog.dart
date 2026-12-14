import 'package:material_ui/material_ui.dart';

import '../features/notes/domain/entities/note.dart';
import 'mat_transparent.dart';
import 'note_file_image.dart';

Future<void> showAiItemAnalysisDialog(
  BuildContext context,
  AiItemAnalysis analysis, {
  Future<void> Function()? onReanalyze,
  Future<void> Function()? onDelete,
}) {
  final engineLabel = [
    analysis.engine.toUpperCase(),
    if (analysis.engineModel != null && analysis.engineModel!.isNotEmpty)
      analysis.engineModel!,
  ].join(' • ');
  final previewPath = analysis.previewPath?.isNotEmpty == true
      ? analysis.previewPath
      : analysis.itemType == 'image'
      ? analysis.itemId
      : null;
  final itemIcon = switch (analysis.itemType) {
    'image' => Icons.photo_outlined,
    'video' => Icons.videocam_outlined,
    'audio' => Icons.audiotrack_rounded,
    _ => Icons.description_outlined,
  };

  return showDialog<void>(
    context: context,
    builder: (dialogContext) => MatTransparentAlertDialog(
      title: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 44,
              height: 44,
              child: previewPath == null
                  ? ColoredBox(
                      color: Theme.of(dialogContext)
                          .colorScheme
                          .primaryContainer,
                      child: Icon(
                        itemIcon,
                        color: Theme.of(dialogContext)
                            .colorScheme
                            .onPrimaryContainer,
                      ),
                    )
                  : NoteFileImage(path: previewPath, fit: BoxFit.cover),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              analysis.itemName,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (onReanalyze != null)
            IconButton(
              tooltip: 'AI ile yeniden incele',
              onPressed: () async {
                Navigator.pop(dialogContext);
                await onReanalyze();
              },
              icon: const Icon(Icons.replay_rounded),
            ),
          if (onDelete != null)
            IconButton(
              tooltip: 'AI sonucunu sil',
              onPressed: () async {
                Navigator.pop(dialogContext);
                await onDelete();
              },
              icon: Icon(
                Icons.delete_outline_rounded,
                color: Theme.of(dialogContext).colorScheme.error,
              ),
            ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'AI incelemesi • $engineLabel',
                style: Theme.of(dialogContext).textTheme.labelMedium?.copyWith(
                  color: Theme.of(dialogContext).colorScheme.onSurfaceVariant,
                ),
              ),
              if (analysis.members.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  'Birlikte incelenen ekler',
                  style: Theme.of(dialogContext).textTheme.titleSmall?.copyWith(
                    color: Theme.of(dialogContext).colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: analysis.members
                      .map(
                        (member) => Chip(
                          label: Text(
                            member.itemName,
                            style: TextStyle(
                              color: Theme.of(dialogContext).colorScheme.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ],
              const SizedBox(height: 12),
              Text(analysis.summary),
              if (analysis.keywords.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  'Anahtar kelimeler',
                  style: Theme.of(dialogContext).textTheme.titleSmall,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: analysis.keywords
                      .map((keyword) => Chip(label: Text(keyword)))
                      .toList(),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Kapat'),
        ),
      ],
    ),
  );
}
