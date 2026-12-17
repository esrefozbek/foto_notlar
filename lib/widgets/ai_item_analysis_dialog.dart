import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../features/notes/domain/entities/note.dart';
import 'mat_transparent.dart';
import 'note_file_image.dart';

Future<void> showAiItemAnalysisDialog(
  BuildContext context,
  AiItemAnalysis analysis, {
  Future<void> Function()? onReanalyze,
  Future<void> Function()? onDelete,
  Future<void> Function()? onChat,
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
    builder: (dialogContext) {
      final theme = Theme.of(dialogContext);
      final scheme = theme.colorScheme;
      final screen = MediaQuery.sizeOf(dialogContext);
      // Geniş ekranda da içerik kadar yer kaplayan kompakt bir pencere;
      // küçük ekranda yükseklik sınırlanır, gövde kaydırılır.
      final maxWidth = math.min(520.0, screen.width - 48);
      final maxHeight = math.max(280.0, math.min(560.0, screen.height - 96));
      return Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight),
          child: MatGlassPanel(
            radius: 28,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Başlık ─────────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 10, 8),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(
                          width: 40,
                          height: 40,
                          child: previewPath == null
                              ? ColoredBox(
                                  color: scheme.primaryContainer,
                                  child: Icon(
                                    itemIcon,
                                    color: scheme.onPrimaryContainer,
                                  ),
                                )
                              : NoteFileImage(
                                  path: previewPath,
                                  fit: BoxFit.cover,
                                ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          analysis.itemName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (onReanalyze != null)
                        IconButton(
                          tooltip: 'AI ile yeniden incele',
                          visualDensity: VisualDensity.compact,
                          onPressed: () async {
                            Navigator.pop(dialogContext);
                            await onReanalyze();
                          },
                          icon: const Icon(Icons.replay_rounded),
                        ),
                      if (onDelete != null)
                        IconButton(
                          tooltip: 'AI sonucunu sil',
                          visualDensity: VisualDensity.compact,
                          onPressed: () async {
                            Navigator.pop(dialogContext);
                            await onDelete();
                          },
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            color: scheme.error,
                          ),
                        ),
                    ],
                  ),
                ),
                // ── Gövde; uzun içerikte yalnızca burası kaydırılır ────
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'AI incelemesi • $engineLabel • '
                          '${MaterialLocalizations.of(dialogContext).formatShortDate(analysis.analyzedAt)}',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        if (analysis.members.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Text(
                            'Birlikte incelenen ekler',
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: scheme.primary,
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
                                        color: scheme.primary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Text(analysis.summary),
                        if (analysis.keywords.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Text(
                            'Anahtar kelimeler',
                            style: theme.textTheme.titleSmall,
                          ),
                          const SizedBox(height: 6),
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
                // ── Alt eylem ──────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (onChat != null)
                        FilledButton.tonalIcon(
                          onPressed: () async {
                            await onChat();
                          },
                          icon: const Icon(Icons.chat_bubble_outline_rounded),
                          label: Text(
                            analysis.chatMessages.isEmpty
                                ? "AI'ya soru sor"
                                : 'Sohbete devam (${analysis.chatMessages.length ~/ 2})',
                          ),
                        ),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: () => Navigator.pop(dialogContext),
                        child: const Text('Kapat'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
