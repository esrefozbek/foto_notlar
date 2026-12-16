import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../widgets/glass_popup_menu.dart';
import '../../../../widgets/note_file_image.dart';
import '../../domain/entities/note.dart';
import 'photo_note_text.dart';

Future<void> showNoteFullScreenImageViewer({
  required BuildContext context,
  required int initialIndex,
  required List<String> imagePaths,
  required PhotoNote? Function(String path) noteForPath,
  required String Function(String path, int index) displayNameForPath,
  required bool Function(String path) hasAiAnalysis,
  required Future<void> Function(
    String action,
    int index,
    String path,
    String name,
  )
  onAction,
}) async {
  final pageController = PageController(initialPage: initialIndex);
  Timer? hideTimer;
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  try {
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      useSafeArea: false,
      builder: (dialogContext) {
        var currentIndex = initialIndex;
        var controlsVisible = true;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final safeInsets = MediaQuery.viewPaddingOf(context);
            final imageCount = imagePaths.length;

            void scheduleHide() {
              hideTimer?.cancel();
              hideTimer = Timer(const Duration(seconds: 4), () {
                if (!context.mounted) return;
                if (controlsVisible) {
                  setDialogState(() => controlsVisible = false);
                }
              });
            }

            void showControls() {
              setDialogState(() => controlsVisible = true);
              scheduleHide();
            }

            void toggleControls() {
              if (controlsVisible) {
                hideTimer?.cancel();
                setDialogState(() => controlsVisible = false);
              } else {
                showControls();
              }
            }

            scheduleHide();

            Widget chrome({required Widget child}) => AnimatedOpacity(
              opacity: controlsVisible ? 1 : 0,
              duration: const Duration(milliseconds: 180),
              child: IgnorePointer(ignoring: !controlsVisible, child: child),
            );

            return Dialog(
              backgroundColor: Colors.black.withValues(alpha: 0.95),
              insetPadding: EdgeInsets.zero,
              child: SizedBox.expand(
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    PageView.builder(
                      controller: pageController,
                      itemCount: imageCount,
                      onPageChanged: (index) {
                        setDialogState(() {
                          currentIndex = index;
                          controlsVisible = true;
                        });
                        scheduleHide();
                      },
                      itemBuilder: (context, index) {
                        final path = imagePaths[index];
                        final caption = noteForPath(path);
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: toggleControls,
                          child: Column(
                            children: [
                              Expanded(
                                child: InteractiveViewer(
                                  key: ValueKey(path),
                                  minScale: 1,
                                  maxScale: 4,
                                  child: NoteFileImage(
                                    path: path,
                                    fit: BoxFit.contain,
                                    width: double.infinity,
                                    height: double.infinity,
                                  ),
                                ),
                              ),
                              if (caption != null && !caption.isEmpty)
                                Container(
                                  width: double.infinity,
                                  padding: EdgeInsets.fromLTRB(
                                    20,
                                    12,
                                    20,
                                    12 + safeInsets.bottom,
                                  ),
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxHeight: 180,
                                    ),
                                    child: SingleChildScrollView(
                                      child: PhotoNoteText(
                                        note: caption,
                                        textColor: Colors.white,
                                        accentColor: const Color(0xFFB39DDB),
                                        fontSize: 14,
                                        shadows: const [
                                          Shadow(
                                            color: Colors.black54,
                                            blurRadius: 6,
                                            offset: Offset(0, 1),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                    Positioned(
                      top: safeInsets.top + 8,
                      left: safeInsets.left + 8,
                      right: safeInsets.right + 8,
                      child: chrome(
                        child: Row(
                          children: [
                            const SizedBox(width: 88),
                            Expanded(
                              child: Center(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black54,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    '${currentIndex + 1} / $imageCount',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Container(
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.45),
                                shape: BoxShape.circle,
                              ),
                              child: GlassPopupMenuButton<String>(
                                tooltip: 'Fotoğraf işlemleri',
                                icon: const Icon(
                                  Icons.more_vert_rounded,
                                  color: Colors.white,
                                ),
                                onSelected: (value) async {
                                  if (currentIndex >= imageCount) return;
                                  final index = currentIndex;
                                  final path = imagePaths[index];
                                  final name = displayNameForPath(path, index);
                                  Navigator.pop(dialogContext);
                                  await onAction(value, index, path, name);
                                },
                                itemBuilder: (ctx) {
                                  final path = imagePaths[currentIndex];
                                  final analyzed = hasAiAnalysis(path);
                                  final caption = noteForPath(path);
                                  final hasCaption =
                                      !(caption?.isEmpty ?? true);
                                  return [
                                    PopupMenuItem(
                                      value: 'note',
                                      child: Row(
                                        children: [
                                          Icon(
                                            hasCaption
                                                ? Icons.sticky_note_2_rounded
                                                : Icons.notes_rounded,
                                            size: 18,
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            hasCaption
                                                ? 'Fotoğraf metnini düzenle'
                                                : 'Fotoğraf metni ekle',
                                          ),
                                        ],
                                      ),
                                    ),
                                    const PopupMenuItem(
                                      value: 'appearance',
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons
                                                .photo_size_select_actual_outlined,
                                            size: 18,
                                          ),
                                          SizedBox(width: 8),
                                          Text('Fotoğraf görünümü'),
                                        ],
                                      ),
                                    ),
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
                                    PopupMenuItem(
                                      value: 'ai',
                                      child: Row(
                                        children: [
                                          Icon(
                                            analyzed
                                                ? Icons.auto_awesome
                                                : Icons.auto_awesome_outlined,
                                            size: 18,
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            analyzed
                                                ? 'AI sonucunu göster'
                                                : 'AI ile incele',
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (analyzed)
                                      const PopupMenuItem(
                                        value: 'ai_reanalyze',
                                        child: Row(
                                          children: [
                                            Icon(
                                              Icons.refresh_rounded,
                                              size: 18,
                                            ),
                                            SizedBox(width: 8),
                                            Text('AI ile yeniden incele'),
                                          ],
                                        ),
                                      ),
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
                                    const PopupMenuItem(
                                      value: 'transfer',
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.drive_file_move_outlined,
                                            size: 18,
                                          ),
                                          SizedBox(width: 8),
                                          Text('Başka Nota Aktar'),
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
                                            style: TextStyle(
                                              color: Colors.redAccent,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ];
                                },
                              ),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.close,
                                color: Colors.white,
                                size: 28,
                              ),
                              tooltip: 'Kapat',
                              onPressed: () => Navigator.pop(dialogContext),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (currentIndex > 0)
                      Positioned(
                        left: safeInsets.left + 10,
                        child: chrome(
                          child: IconButton(
                            icon: const Icon(
                              Icons.chevron_left,
                              color: Colors.white,
                              size: 40,
                            ),
                            onPressed: () => pageController.previousPage(
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOut,
                            ),
                          ),
                        ),
                      ),
                    if (currentIndex < imageCount - 1)
                      Positioned(
                        right: safeInsets.right + 10,
                        child: chrome(
                          child: IconButton(
                            icon: const Icon(
                              Icons.chevron_right,
                              color: Colors.white,
                              size: 40,
                            ),
                            onPressed: () => pageController.nextPage(
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOut,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  } finally {
    hideTimer?.cancel();
    pageController.dispose();
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }
}
