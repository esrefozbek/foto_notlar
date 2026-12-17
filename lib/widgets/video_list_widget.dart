import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:video_player/video_player.dart';

import '../features/notes/data/datasources/local/note_file_storage.dart';
import '../models/note.dart';
import '../services/ai_animation_controller.dart';
import '../services/bottom_bar_shadow_controller.dart';
import '../services/media_spacing_controller.dart';
import '../services/photo_shadow_controller.dart';
import 'bottom_bar_shadow_studio.dart';
import 'note_file_image.dart';
import 'rename_item_dialog.dart';
import 'selection_indicator.dart';
import 'ai_indexed_badge.dart';
import 'ai_glow_border.dart';
import 'glass_popup_menu.dart';
import 'mat_transparent.dart';
import 'media_card_geometry.dart';
import 'media_list_card.dart';

class VideoListWidget extends StatelessWidget {
  final List<VideoItem> videos;
  final Function(int index) onDelete;
  final Function(int index, String newName) onRename;
  final Function(int index)? onTransfer;
  final Function(int index)? onShare;
  final Function(int index)? onGenerateThumbnail;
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

  /// `list` dikey liste, `strip` yatay şerit (fotoğraflar gibi).
  final String layout;

  /// Düzen anahtarına basıldığında çağrılır; seçim notla saklanır.
  final ValueChanged<String>? onLayoutChanged;

  /// Şerit (fotoğraf kartı) görünümündeki kart ölçüsü. Not düzenleyici
  /// fotoğraf görünümü ölçüsünü verir; böylece video kartları da sabit
  /// dikdörtgen yerine fotoğraf kartlarıyla aynı boyutta çizilir.
  final double cardWidth;
  final double cardHeight;

  /// Kart (şerit) görünümünün sonuna eklenen "Yeni video ekle" kartının
  /// eylemi. Verilmezse ekleme kartı gösterilmez.
  final VoidCallback? onAddVideo;

  /// Liste kartlarının cam tonunu notun zemin rengine uydurmak için.
  final Color? surfaceColor;

  const VideoListWidget({
    super.key,
    required this.videos,
    required this.onDelete,
    required this.onRename,
    this.onTransfer,
    this.onShare,
    this.onGenerateThumbnail,
    this.onAddVideo,
    this.surfaceColor,
    this.accentColor,
    this.selectionMode = false,
    this.selectedIds = const {},
    this.onItemLongPress,
    this.onSelectionTap,
    this.onAiAction,
    this.onAiReanalyze,
    this.aiIndexedIds = const {},
    this.aiBusyIds = const {},
    this.layout = 'list',
    this.onLayoutChanged,
    this.cardWidth = 214,
    this.cardHeight = 150,
  });

  Future<void> _showRenameDialog(BuildContext context, int index) async {
    final newName = await showRenameItemDialog(
      context: context,
      title: 'Video Adını Değiştir',
      labelText: 'Video Adı',
      initialValue: videos[index].name,
    );
    if (newName != null) {
      onRename(index, newName);
    }
  }

  void _openVideoPlayer(BuildContext context, int index) {
    showDialog(
      context: context,
      useSafeArea: false,
      builder: (ctx) => VideoPlayerDialog(
        videos: videos,
        initialIndex: index,
        hasAiAnalysis: (i) =>
            i >= 0 && i < videos.length && aiIndexedIds.contains(videos[i].id),
        onMenuAction: (action, i) {
          switch (action) {
            case 'rename':
              _showRenameDialog(context, i);
            case 'share':
              onShare?.call(i);
            case 'transfer':
              onTransfer?.call(i);
            case 'ai':
              onAiAction?.call(i);
            case 'ai_reanalyze':
              onAiReanalyze?.call(i);
            case 'delete':
              onDelete(i);
          }
        },
      ),
    );
  }

  Future<void> _openInSystemPlayer(
    BuildContext context,
    VideoItem video,
  ) async {
    try {
      if (kIsWeb) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Web ortamında sistem oynatıcısı desteklenmez, dahili oynatıcıyı kullanın.',
            ),
          ),
        );
        return;
      }
      if (video.filePath.isNotEmpty) {
        final result = await OpenFilex.open(video.filePath);
        if (result.type != ResultType.done && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Video açılamadı: ${result.message}')),
          );
        }
        return;
      }
      if (video.filePath.isEmpty) {
        throw StateError('Video dosyasının yerel yolu bulunamadı.');
      }
      final result = await OpenFilex.open(video.filePath);
      if (result.type != ResultType.done && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Video açılamadı: ${result.message}')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Video açılırken hata: $e')));
      }
    }
  }

  String _formatSize(int bytes) {
    if (bytes <= 0) return '';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    if (videos.isEmpty) return const SizedBox.shrink();
    final accentColor =
        this.accentColor ?? Theme.of(context).colorScheme.primary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.videocam_rounded, size: 20, color: accentColor),
            const SizedBox(width: 6),
            Text(
              'Videolar (${videos.length})',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: accentColor,
              ),
            ),
            const Spacer(),
            if (onLayoutChanged != null)
              _VideoLayoutToggle(
                layout: layout,
                accentColor: accentColor,
                onChanged: onLayoutChanged!,
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (layout == 'strip')
          _buildStrip(context, accentColor)
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: videos.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) =>
                _buildListRow(context, index, accentColor),
          ),
      ],
    );
  }

  Widget _buildListRow(BuildContext context, int index, Color accentColor) {
    final video = videos[index];
    final isSelected = selectedIds.contains(video.id);
    final aiBusy = aiBusyIds.contains(video.id);
    return GestureDetector(
      onLongPress: onItemLongPress == null
          ? null
          : () => onItemLongPress!(index),
      onTap: selectionMode ? () => onSelectionTap?.call(index) : null,
      child: MediaListCardFrame(
        isVideo: true,
        selected: isSelected,
        busy: aiBusy,
        accentColor: accentColor,
        surfaceColor: surfaceColor,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              // Oynat butonu: küçük görsel boyutu ve köşesi liste kartı
              // ayarından gelir; oynat ve AI rozetleri görselin içindedir.
              MediaListThumbnail(
                isVideo: true,
                selected: isSelected,
                accentColor: accentColor,
                showAi: aiIndexedIds.contains(video.id),
                aiBusy: aiBusy,
                showPlayBadge: video.thumbnailFilePath.isNotEmpty,
                onTap: selectionMode
                    ? () => onSelectionTap?.call(index)
                    : () => _openVideoPlayer(context, index),
                child: video.thumbnailFilePath.isNotEmpty
                    ? NoteFileImage(
                        path: video.thumbnailFilePath,
                        fit: BoxFit.cover,
                      )
                    : ColoredBox(
                        color: Colors.red.shade700,
                        child: Center(
                          child: Icon(
                            Icons.play_circle_fill_rounded,
                            color: Colors.white.withValues(alpha: 0.92),
                            size: 28,
                          ),
                        ),
                      ),
              ),
              const SizedBox(width: 12),

              // Bilgiler
              Expanded(
                child: InkWell(
                  onTap: selectionMode
                      ? () => onSelectionTap?.call(index)
                      : () => _openVideoPlayer(context, index),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        video.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.red.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              'MP4 / VİDEO',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                color: accentColor,
                              ),
                            ),
                          ),
                          if (video.sizeBytes > 0) ...[
                            const SizedBox(width: 6),
                            Text(
                              _formatSize(video.sizeBytes),
                              style: TextStyle(
                                fontSize: 11,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              // Menü
              if (selectionMode)
                SelectionIndicator(
                  isSelected: isSelected,
                  accentColor: accentColor,
                )
              else
                _buildMenu(context, index),
            ],
          ),
        ),
      ),
    );
  }

  /// Yatay şerit düzeni: fotoğraf şeridiyle aynı ritim, kapak + oynat.
  ///
  /// Şerit yüksekliği gölge ve AI ışık halesi ayarına göre nefes payı
  /// bırakır; böylece kart gölgesi ve ışık üstten/alttan kırpılmaz.
  Widget _buildStrip(BuildContext context, Color accentColor) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        PhotoShadowController.instance,
        VideoShadowController.instance,
        AiAnimationController.instance,
        MediaSpacingController.instance,
      ]),
      builder: (context, _) {
        final shadow = VideoShadowController.instance.settings;
        final cardCorners = PhotoShadowLimits.clamp(shadow)
            .effectiveBorderRadius;
        // AI ışık halesi yalnızca işlem sürerken görünür; boşuna boşluk
        // bırakmamak için pay sadece o an çalışan video varsa verilir.
        final glow = aiBusyIds.isNotEmpty
            ? AiGlowGeometry.extent(AiAnimationController.instance.settings)
            : 0.0;
        final top = math.max(PhotoShadowLimits.topAllowance(shadow), glow);
        final bottom = math.max(
          PhotoShadowLimits.bottomAllowance(shadow),
          glow,
        );
        // Şerit tam genişlikte olduğu için 20 px'lik sayfa boşluğu ekran
        // kenarında nefes payı bırakır; gölge yönüne göre ekstra pay
        // eklenmez. AI halesi için yalnızca işlem sürerken pay verilir.
        const baseHorizontal = 20.0;
        final leftPadding = math.max(baseHorizontal, glow);
        final rightPadding = math.max(baseHorizontal, glow);
        final spacing = MediaSpacingController.instance.videoSpacing;
        final showAddCard = !selectionMode && onAddVideo != null;
        // Şerit, not sayfasının 20 px'lik iç boşluğundan bağımsız olarak
        // ekran genişliğine yayılır; gölge nefes payı iki kez eklenmez.
        final safePadding = MediaQuery.paddingOf(context);
        final stripWidth =
            MediaQuery.sizeOf(context).width -
            safePadding.left -
            safePadding.right;
        return SizedBox(
          height: cardHeight + top + bottom,
          child: OverflowBox(
            alignment: Alignment.center,
            minWidth: stripWidth,
            maxWidth: stripWidth,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              // Gölge, 20 px'lik sayfa boşluğuna taşabilsin diye liste
              // kenarında kırpılmaz.
              clipBehavior: Clip.none,
              padding: EdgeInsets.only(
                top: top,
                bottom: bottom,
                left: leftPadding,
                right: rightPadding,
              ),
              itemCount: videos.length + (showAddCard ? 1 : 0),
              separatorBuilder: (_, _) => SizedBox(width: spacing),
              itemBuilder: (context, index) {
                if (index >= videos.length) return _buildAddCard(context);
                return _buildStripCard(
                  context,
                  index,
                  accentColor,
                  cardCorners,
                );
              },
            ),
          ),
        );
      },
    );
  }

  /// Şeridin sonundaki "Yeni video ekle" kartı.
  Widget _buildAddCard(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final compact = cardWidth < 104 || cardHeight < 104;
    return SizedBox(
      width: cardWidth,
      height: cardHeight,
      child: InkWell(
        onTap: onAddVideo,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          decoration: BoxDecoration(
            color: scheme.surface.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: scheme.outlineVariant, width: 1.5),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.video_call_outlined,
                size: compact ? 24 : 36,
                color: scheme.onSurfaceVariant,
              ),
              if (!compact) ...[
                const SizedBox(height: 8),
                Text(
                  'Yeni video ekle',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStripCard(
    BuildContext context,
    int index,
    Color accentColor,
    BorderRadius cardCorners,
  ) {
    final video = videos[index];
    final isSelected = selectedIds.contains(video.id);
    final aiBusy = aiBusyIds.contains(video.id);
    // Rozet ve menü, kartın yuvarlatılmış köşesinin içinde kalacak şekilde
    // köşe yarıçapına göre içeriden konumlanır.
    final badgeInset = mediaCircularOverlayInset(
      radius: cardCorners.topLeft.x,
      cardWidth: cardWidth,
      cardHeight: cardHeight,
      // Kompakt rozet ~19 px; çalışırken %20 büyüdüğü için 23 px pay.
      overlayDiameter: 23,
    );
    final topRightInset = mediaCircularOverlayInset(
      radius: cardCorners.topRight.x,
      cardWidth: cardWidth,
      cardHeight: cardHeight,
      overlayDiameter: 30,
    );
    return GestureDetector(
      onLongPress: onItemLongPress == null
          ? null
          : () => onItemLongPress!(index),
      onTap: selectionMode
          ? () => onSelectionTap?.call(index)
          : () => _openVideoPlayer(context, index),
      child: PhotoShadowFrame(
        isVideo: true,
        childBuilder: (radius) => AiGlowBorder(
          busy: aiBusy,
          corners: radius,
          child: SizedBox(
            width: cardWidth,
            height: cardHeight,
            child: ClipRRect(
              borderRadius: radius,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (video.thumbnailFilePath.isNotEmpty)
                    NoteFileImage(
                      path: video.thumbnailFilePath,
                      fit: BoxFit.cover,
                    )
                  else
                    ColoredBox(
                      color: Colors.red.shade900,
                      child: const Center(
                        child: Icon(
                          Icons.videocam_rounded,
                          color: Colors.white54,
                          size: 30,
                        ),
                      ),
                    ),
                  // Alt gradyan: ad okunabilsin.
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(10, 20, 10, 8),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.72),
                          ],
                        ),
                      ),
                      child: Text(
                        video.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  Center(
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.42),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 26,
                      ),
                    ),
                  ),
                  if (aiIndexedIds.contains(video.id) || aiBusy)
                    Positioned(
                      top: badgeInset,
                      left: badgeInset,
                      child: AiIndexedBadge(compact: true, busy: aiBusy),
                    ),
                  Positioned(
                    top: topRightInset,
                    right: topRightInset,
                    child: selectionMode
                        ? SelectionIndicator(
                            isSelected: isSelected,
                            accentColor: accentColor,
                          )
                        : Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              shape: BoxShape.circle,
                            ),
                            child: _buildMenu(
                              context,
                              index,
                              iconColor: Colors.white,
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Video görünümü seçicisi: liste ya da fotoğraf kartı (şerit) düzeni.
  Future<void> _showVideoLayoutPicker(BuildContext context) async {
    final selected = await showMatTransparentSheet<String>(
      context: context,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        final scheme = theme.colorScheme;
        Widget option(
          String value,
          IconData icon,
          String title,
          String subtitle,
        ) {
          final active = layout == value;
          return ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            leading: Icon(
              icon,
              color: active ? scheme.primary : scheme.onSurfaceVariant,
            ),
            title: Text(
              title,
              style: TextStyle(
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            subtitle: Text(subtitle),
            trailing: active
                ? Icon(Icons.check_circle_rounded, color: scheme.primary)
                : null,
            onTap: () => Navigator.of(sheetContext).pop(value),
          );
        }

        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(
                      Icons.videocam_outlined,
                      size: 20,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Görünüm',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                option(
                  'list',
                  Icons.view_agenda_outlined,
                  'Liste',
                  'Videolar alt alta, geniş satırlar',
                ),
                option(
                  'strip',
                  Icons.view_carousel_outlined,
                  'Fotoğraf kartı (şerit)',
                  'Fotoğraflar gibi yan yana kartlar',
                ),
              ],
            ),
          ),
        );
      },
    );
    if (selected != null && selected != layout) {
      onLayoutChanged?.call(selected);
    }
  }

  /// Liste ve şerit düzenlerinde ortak ⋮ menüsü.
  Widget _buildMenu(BuildContext context, int index, {Color? iconColor}) {
    final video = videos[index];
    return GlassPopupMenuButton<String>(
      icon: Icon(
        Icons.more_vert,
        size: 20,
        color: iconColor ?? Theme.of(context).colorScheme.onSurfaceVariant,
      ),
      onSelected: (val) {
        if (val == 'play') {
          _openVideoPlayer(context, index);
        } else if (val == 'appearance') {
          _showVideoLayoutPicker(context);
        } else if (val == 'open_system') {
          _openInSystemPlayer(context, video);
        } else if (val == 'rename') {
          _showRenameDialog(context, index);
        } else if (val == 'transfer') {
          onTransfer?.call(index);
        } else if (val == 'share') {
          onShare?.call(index);
        } else if (val == 'ai') {
          onAiAction?.call(index);
        } else if (val == 'ai_reanalyze') {
          onAiReanalyze?.call(index);
        } else if (val == 'thumbnail') {
          onGenerateThumbnail?.call(index);
        } else if (val == 'delete') {
          onDelete(index);
        }
      },
      itemBuilder: (_) => [
        if (video.thumbnailFilePath.isEmpty && onGenerateThumbnail != null)
          const PopupMenuItem(
            value: 'thumbnail',
            child: Row(
              children: [
                Icon(Icons.image_search_outlined, size: 18),
                SizedBox(width: 8),
                Text('Önizlemeyi oluştur'),
              ],
            ),
          ),
        const PopupMenuItem(
          value: 'play',
          child: Row(
            children: [
              Icon(Icons.play_arrow_rounded, size: 18, color: Colors.red),
              SizedBox(width: 8),
              Text('Uygulamada Oynat'),
            ],
          ),
        ),
        if (onLayoutChanged != null)
          const PopupMenuItem(
            value: 'appearance',
            child: Row(
              children: [
                Icon(Icons.view_carousel_outlined, size: 18),
                SizedBox(width: 8),
                Text('Görünüm'),
              ],
            ),
          ),
        if (!kIsWeb)
          const PopupMenuItem(
            value: 'open_system',
            child: Row(
              children: [
                Icon(Icons.open_in_new_rounded, size: 18),
                SizedBox(width: 8),
                Text('Cihaz Oynatıcısında Aç'),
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
                Icon(Icons.drive_file_move_outlined, size: 18),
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
                  aiIndexedIds.contains(video.id)
                      ? Icons.auto_awesome
                      : Icons.auto_awesome_outlined,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Text(
                  aiIndexedIds.contains(video.id)
                      ? 'AI sonucunu göster'
                      : 'AI ile incele',
                ),
              ],
            ),
          ),
        if (onAiReanalyze != null && aiIndexedIds.contains(video.id))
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
              Icon(Icons.delete_outline, size: 18, color: Colors.redAccent),
              SizedBox(width: 8),
              Text('Sil', style: TextStyle(color: Colors.redAccent)),
            ],
          ),
        ),
      ],
    );
  }
}

/// Video bölümü için liste/şerit düzeni anahtarı.
class _VideoLayoutToggle extends StatelessWidget {
  const _VideoLayoutToggle({
    required this.layout,
    required this.accentColor,
    required this.onChanged,
  });

  final String layout;
  final Color accentColor;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final onAccent =
        ThemeData.estimateBrightnessForColor(accentColor) == Brightness.dark
        ? Colors.white
        : Colors.black87;
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _button(
            value: 'list',
            icon: Icons.view_agenda_outlined,
            tooltip: 'Liste görünümü',
            scheme: scheme,
            onAccent: onAccent,
          ),
          _button(
            value: 'strip',
            icon: Icons.view_carousel_outlined,
            tooltip: 'Şerit görünümü',
            scheme: scheme,
            onAccent: onAccent,
          ),
        ],
      ),
    );
  }

  Widget _button({
    required String value,
    required IconData icon,
    required String tooltip,
    required ColorScheme scheme,
    required Color onAccent,
  }) {
    final selected = layout == value;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: () => onChanged(value),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: 30,
          height: 26,
          decoration: BoxDecoration(
            color: selected ? accentColor : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            icon,
            size: 17,
            color: selected ? onAccent : scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

// ── Gerçek Video Oynatıcı Dialog ─────────────────────────────────────────────
class VideoPlayerDialog extends StatefulWidget {
  const VideoPlayerDialog({
    super.key,
    required this.videos,
    required this.initialIndex,
    this.onMenuAction,
    this.hasAiAnalysis,
  });

  final List<VideoItem> videos;
  final int initialIndex;

  /// Oynatıcı menüsünden seçilen işlem; oynatıcı kapatıldıktan sonra çağrılır.
  final void Function(String action, int index)? onMenuAction;

  /// Belirtilen sıradaki videonun AI analizi var mı?
  final bool Function(int index)? hasAiAnalysis;

  @override
  State<VideoPlayerDialog> createState() => _VideoPlayerDialogState();
}

class _VideoPlayerDialogState extends State<VideoPlayerDialog> {
  VideoPlayerController? _controller;
  late int _currentIndex;
  int _playerGeneration = 0;
  bool _isLoading = true;
  bool _isSwitchingVideo = false;
  bool _isFullscreen = false;
  String? _errorMsg;
  String? _cachedFilePath;
  String? _webObjectUrl;
  bool _isMuted = false;

  VideoItem get _currentVideo => widget.videos[_currentIndex];

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _initVideoPlayer();
  }

  Future<void> _initVideoPlayer() async {
    final generation = ++_playerGeneration;
    VideoPlayerController? controller;
    try {
      if (kIsWeb) {
        final objectUrl = await NoteFileStorage.createObjectUrl(
          _currentVideo.filePath,
        );
        if (!mounted || generation != _playerGeneration) {
          NoteFileStorage.releaseObjectUrl(objectUrl);
          return;
        }
        _webObjectUrl = objectUrl;
        controller = VideoPlayerController.networkUrl(Uri.parse(objectUrl));
      } else if (_currentVideo.filePath.isNotEmpty) {
        final file = File(_currentVideo.filePath);
        _cachedFilePath = file.path;
        controller = VideoPlayerController.file(file);
      } else {
        throw StateError('Video dosyasının yerel yolu bulunamadı.');
      }

      _controller = controller;
      await controller.initialize();
      if (!mounted || generation != _playerGeneration) return;

      controller.addListener(_onControllerUpdate);
      await controller.play();
      if (!mounted || generation != _playerGeneration) return;
      setState(() => _isLoading = false);
    } catch (e) {
      if (mounted && generation == _playerGeneration) {
        setState(() {
          _isLoading = false;
          _errorMsg = 'Video yüklenirken hata oluştu: $e';
        });
      }
    }
  }

  void _onControllerUpdate() {
    if (mounted) setState(() {});
  }

  Future<void> _showVideoAt(int index) async {
    if (index < 0 ||
        index >= widget.videos.length ||
        index == _currentIndex ||
        _isSwitchingVideo) {
      return;
    }

    _isSwitchingVideo = true;
    _playerGeneration++;
    final previousController = _controller;
    _controller = null;
    previousController?.removeListener(_onControllerUpdate);
    await previousController?.dispose();
    if (_webObjectUrl != null) {
      NoteFileStorage.releaseObjectUrl(_webObjectUrl!);
      _webObjectUrl = null;
    }
    if (!mounted) return;

    setState(() {
      _currentIndex = index;
      _isLoading = true;
      _errorMsg = null;
      _cachedFilePath = null;
      _isMuted = false;
    });

    try {
      await _initVideoPlayer();
    } finally {
      if (mounted) setState(() => _isSwitchingVideo = false);
    }
  }

  Future<void> _toggleFullscreen() async {
    final enteringFullscreen = !_isFullscreen;
    await SystemChrome.setEnabledSystemUIMode(
      enteringFullscreen
          ? SystemUiMode.immersiveSticky
          : SystemUiMode.edgeToEdge,
    );
    if (mounted) setState(() => _isFullscreen = enteringFullscreen);
  }

  @override
  void dispose() {
    _playerGeneration++;
    _controller?.removeListener(_onControllerUpdate);
    _controller?.dispose();
    if (_webObjectUrl != null) {
      NoteFileStorage.releaseObjectUrl(_webObjectUrl!);
    }
    if (_isFullscreen) {
      unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    }
    super.dispose();
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _openExternal() async {
    if (_cachedFilePath != null) {
      await OpenFilex.open(_cachedFilePath!);
    }
  }

  Widget _buildVideoSurface(bool isPlaying) {
    final aspectRatio = _controller!.value.aspectRatio > 0
        ? _controller!.value.aspectRatio
        : 16 / 9;
    return AspectRatio(
      aspectRatio: aspectRatio,
      child: Stack(
        alignment: Alignment.center,
        children: [
          VideoPlayer(_controller!),
          GestureDetector(
            onTap: () {
              if (isPlaying) {
                _controller!.pause();
              } else {
                _controller!.play();
              }
            },
            child: Container(
              color: Colors.transparent,
              child: Center(
                child: AnimatedOpacity(
                  opacity: isPlaying ? 0.0 : 0.8,
                  duration: const Duration(milliseconds: 200),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: const BoxDecoration(
                      color: Colors.black54,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      size: 48,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVideoNavigationArea(Widget videoContent) {
    final videoSurface = GestureDetector(
      onHorizontalDragEnd: _handleVideoSwipe,
      child: videoContent,
    );
    if (widget.videos.length < 2) {
      return Center(child: videoSurface);
    }

    return Row(
      children: [
        SizedBox(
          width: 48,
          height: 48,
          child: _currentIndex > 0
              ? _navigationButton(
                  icon: Icons.chevron_left_rounded,
                  tooltip: 'Önceki video',
                  onPressed: () => _showVideoAt(_currentIndex - 1),
                )
              : null,
        ),
        const SizedBox(width: 4),
        Expanded(child: Center(child: videoSurface)),
        const SizedBox(width: 4),
        SizedBox(
          width: 48,
          height: 48,
          child: _currentIndex < widget.videos.length - 1
              ? _navigationButton(
                  icon: Icons.chevron_right_rounded,
                  tooltip: 'Sonraki video',
                  onPressed: () => _showVideoAt(_currentIndex + 1),
                )
              : null,
        ),
      ],
    );
  }

  void _handleVideoSwipe(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (velocity < -300) {
      _showVideoAt(_currentIndex + 1);
    } else if (velocity > 300) {
      _showVideoAt(_currentIndex - 1);
    }
  }

  Widget _navigationButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    return Material(
      color: Colors.black54,
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: tooltip,
        icon: Icon(icon, color: Colors.white, size: 32),
        onPressed: _isSwitchingVideo ? null : onPressed,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasController =
        _controller != null && _controller!.value.isInitialized;
    final isPlaying = hasController && _controller!.value.isPlaying;
    final position = hasController
        ? _controller!.value.position
        : Duration.zero;
    final duration = hasController
        ? _controller!.value.duration
        : Duration.zero;
    final safeInsets = MediaQuery.viewPaddingOf(context);
    final videoContent = _isLoading
        ? const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(color: Colors.redAccent),
                SizedBox(height: 12),
                Text(
                  'Video yükleniyor...',
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ],
            ),
          )
        : _errorMsg != null
        ? Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  size: 48,
                  color: Colors.redAccent,
                ),
                const SizedBox(height: 12),
                Text(
                  _errorMsg!,
                  style: const TextStyle(color: Colors.white70),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                if (!kIsWeb && _cachedFilePath != null)
                  ElevatedButton.icon(
                    icon: const Icon(Icons.open_in_new_rounded),
                    label: const Text('Yine de Dış Oynatıcıda Dene'),
                    onPressed: _openExternal,
                  ),
              ],
            ),
          )
        : hasController
        ? _buildVideoSurface(isPlaying)
        : const SizedBox.shrink();
    final videoArea = _buildVideoNavigationArea(videoContent);

    return Dialog(
      backgroundColor: Colors.black,
      insetPadding: _isFullscreen
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(_isFullscreen ? 0 : 16),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: _isFullscreen ? MainAxisSize.max : MainAxisSize.min,
        children: [
          // Başlık Çubuğu
          Container(
            padding: EdgeInsets.fromLTRB(
              16 + (_isFullscreen ? safeInsets.left : 0),
              _isFullscreen ? safeInsets.top + 8 : 8,
              16 + (_isFullscreen ? safeInsets.right : 0),
              8,
            ),
            color: Colors.black87,
            child: Row(
              children: [
                const Icon(
                  Icons.videocam_rounded,
                  color: Colors.redAccent,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _currentVideo.name,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (!kIsWeb && _cachedFilePath != null)
                  IconButton(
                    icon: const Icon(
                      Icons.open_in_new_rounded,
                      color: Colors.white70,
                      size: 20,
                    ),
                    tooltip: 'Cihaz Oynatıcısında Aç',
                    onPressed: _openExternal,
                  ),
                IconButton(
                  icon: Icon(
                    _isFullscreen
                        ? Icons.fullscreen_exit_rounded
                        : Icons.fullscreen_rounded,
                    color: Colors.white,
                  ),
                  tooltip: _isFullscreen ? 'Tam ekrandan çık' : 'Tam ekran',
                  onPressed: _toggleFullscreen,
                ),
                if (widget.onMenuAction != null)
                  GlassPopupMenuButton<String>(
                    tooltip: 'Video işlemleri',
                    icon: const Icon(
                      Icons.more_vert_rounded,
                      color: Colors.white,
                    ),
                    onSelected: (value) {
                      final index = _currentIndex;
                      Navigator.pop(context);
                      widget.onMenuAction!(value, index);
                    },
                    itemBuilder: (ctx) {
                      final hasAnalysis =
                          widget.hasAiAnalysis?.call(_currentIndex) ?? false;
                      return [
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
                                hasAnalysis
                                    ? Icons.auto_awesome
                                    : Icons.auto_awesome_outlined,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                hasAnalysis
                                    ? 'AI sonucunu göster'
                                    : 'AI ile incele',
                              ),
                            ],
                          ),
                        ),
                        if (hasAnalysis)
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
                              Icon(Icons.drive_file_move_outlined, size: 18),
                              SizedBox(width: 8),
                              Text('Başka Nota Aktar'),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(
                                Icons.delete_outline,
                                size: 18,
                                color: Colors.redAccent,
                              ),
                              const SizedBox(width: 8),
                              const Text(
                                'Sil',
                                style: TextStyle(color: Colors.redAccent),
                              ),
                            ],
                          ),
                        ),
                      ];
                    },
                  ),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.white),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),

          // Video Alanı
          if (_isFullscreen)
            Expanded(child: videoArea)
          else
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.55,
              ),
              child: videoArea,
            ),

          if (hasController)
            Container(
              color: Colors.black87,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // İlerleme Çubuğu
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 6,
                      ),
                      activeTrackColor: Colors.redAccent,
                      thumbColor: Colors.redAccent,
                      inactiveTrackColor: Colors.white24,
                    ),
                    child: Slider(
                      value: duration.inMilliseconds > 0
                          ? position.inMilliseconds
                                .clamp(0, duration.inMilliseconds)
                                .toDouble()
                          : 0.0,
                      max: duration.inMilliseconds > 0
                          ? duration.inMilliseconds.toDouble()
                          : 1.0,
                      onChanged: (val) {
                        _controller!.seekTo(
                          Duration(milliseconds: val.toInt()),
                        );
                      },
                    ),
                  ),

                  // Alt Kontrol Butonları & Süre
                  Row(
                    children: [
                      // Oynat / Duraklat
                      IconButton(
                        icon: Icon(
                          isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 28,
                        ),
                        onPressed: () {
                          if (isPlaying) {
                            _controller!.pause();
                          } else {
                            _controller!.play();
                          }
                        },
                      ),

                      // Yeniden Başlat
                      IconButton(
                        icon: const Icon(
                          Icons.replay_rounded,
                          color: Colors.white70,
                          size: 22,
                        ),
                        tooltip: 'Başa Sar',
                        onPressed: () {
                          _controller!.seekTo(Duration.zero);
                          _controller!.play();
                        },
                      ),

                      // Ses Aç / Kapa
                      IconButton(
                        icon: Icon(
                          _isMuted
                              ? Icons.volume_off_rounded
                              : Icons.volume_up_rounded,
                          color: Colors.white70,
                          size: 22,
                        ),
                        onPressed: () {
                          setState(() {
                            _isMuted = !_isMuted;
                            _controller!.setVolume(_isMuted ? 0.0 : 1.0);
                          });
                        },
                      ),

                      const Spacer(),

                      // Süre: 00:15 / 01:23
                      if (widget.videos.length > 1)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Text(
                            '${_currentIndex + 1}/${widget.videos.length}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      Text(
                        '${_formatDuration(position)} / ${_formatDuration(duration)}',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
