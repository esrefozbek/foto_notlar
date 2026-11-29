import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../models/note.dart';

/// Not listesinde ve ızgara görünümünde kullanılan kart widget'ı.
///
/// [imageBytes] parent tarafından (thumbnail cache'inden) sağlanır;
/// bu widget içinde base64 decode yapılmaz.
class NoteCard extends StatelessWidget {
  const NoteCard({
    super.key,
    required this.note,
    required this.onTap,
    required this.onDelete,
    required this.onLongPress,
    this.imageBytes,
    this.isCompact = false,
  });

  final Note note;
  final Uint8List? imageBytes;
  final bool isCompact;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final cardColor = Color(note.colorValue);
    final isDark =
        ThemeData.estimateBrightnessForColor(cardColor) == Brightness.dark;
    final textColor = isDark ? Colors.white : Colors.black87;
    final secondaryTextColor = isDark ? Colors.white70 : Colors.black54;

    return GestureDetector(
      onLongPress: onLongPress,
      child: Card(
        color: cardColor,
        elevation: note.isPinned ? 4 : 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: note.isPinned
                ? Colors.deepPurple.withValues(alpha: 0.5)
                : Colors.grey.withValues(alpha: 0.2),
            width: note.isPinned ? 1.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: isCompact
              ? _CompactLayout(
                  note: note,
                  imageBytes: imageBytes,
                  textColor: textColor,
                  secondaryTextColor: secondaryTextColor,
                  onDelete: onDelete,
                )
              : _GridLayout(
                  note: note,
                  imageBytes: imageBytes,
                  textColor: textColor,
                  secondaryTextColor: secondaryTextColor,
                  onDelete: onDelete,
                ),
        ),
      ),
    );
  }
}

// ── Kompakt (liste) düzen ────────────────────────────────────────────────────

class _CompactLayout extends StatelessWidget {
  const _CompactLayout({
    required this.note,
    required this.imageBytes,
    required this.textColor,
    required this.secondaryTextColor,
    required this.onDelete,
  });

  final Note note;
  final Uint8List? imageBytes;
  final Color textColor;
  final Color secondaryTextColor;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (imageBytes != null)
          _ThumbnailBox(note: note, imageBytes: imageBytes!),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _TitleRow(note: note, textColor: textColor),
                if (note.hasAudio ||
                    note.hasDocuments ||
                    note.hasVideos ||
                    note.hasLocation ||
                    note.hasReminder ||
                    note.hasAiIndex) ...[
                  const SizedBox(height: 4),
                  _BadgeRow(note: note),
                ],
                const SizedBox(height: 4),
                Text(
                  note.content,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: secondaryTextColor),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      DateFormat(
                        'd MMM yyyy, HH:mm',
                        'tr_TR',
                      ).format(note.updatedAt),
                      style: TextStyle(fontSize: 11, color: secondaryTextColor),
                    ),
                    _DeleteButton(
                      secondaryTextColor: secondaryTextColor,
                      onDelete: onDelete,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ── Izgara düzen ─────────────────────────────────────────────────────────────

class _GridLayout extends StatelessWidget {
  const _GridLayout({
    required this.note,
    required this.imageBytes,
    required this.textColor,
    required this.secondaryTextColor,
    required this.onDelete,
  });

  final Note note;
  final Uint8List? imageBytes;
  final Color textColor;
  final Color secondaryTextColor;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (imageBytes != null)
          Expanded(
            flex: 4,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.memory(imageBytes!, fit: BoxFit.cover),
                if (note.isPinned)
                  Positioned(
                    top: 6,
                    left: 6,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.deepPurple.withValues(alpha: 0.85),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.push_pin_rounded,
                        size: 12,
                        color: Colors.white,
                      ),
                    ),
                  ),
                if (note.imagesBase64.length > 1)
                  Positioned(
                    bottom: 6,
                    right: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.photo_library,
                            size: 12,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '+${note.imagesBase64.length - 1}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        Expanded(
          flex: imageBytes != null ? 3 : 5,
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _TitleRow(
                  note: note,
                  textColor: textColor,
                  hidePinWhenImagePresent: true,
                  imageBytes: imageBytes,
                ),
                if (note.hasAudio ||
                    note.hasDocuments ||
                    note.hasVideos ||
                    note.hasLocation ||
                    note.hasReminder ||
                    note.hasAiIndex) ...[
                  const SizedBox(height: 3),
                  _BadgeRow(note: note),
                ],
                const SizedBox(height: 4),
                Expanded(
                  child: Text(
                    note.content,
                    maxLines: imageBytes != null ? 2 : 4,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: secondaryTextColor),
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      DateFormat('d MMM yyyy', 'tr_TR').format(note.updatedAt),
                      style: TextStyle(fontSize: 10, color: secondaryTextColor),
                    ),
                    _DeleteButton(
                      secondaryTextColor: secondaryTextColor,
                      onDelete: onDelete,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ── Küçük yardımcı widget'lar ────────────────────────────────────────────────

/// Listte thumbnail; birden fazla foto varsa "+N" rozeti gösterir.
class _ThumbnailBox extends StatelessWidget {
  const _ThumbnailBox({required this.note, required this.imageBytes});

  final Note note;
  final Uint8List imageBytes;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 100,
      height: 100,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.memory(imageBytes, fit: BoxFit.cover),
          if (note.imagesBase64.length > 1)
            Positioned(
              bottom: 4,
              right: 4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '+${note.imagesBase64.length - 1}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Başlık satırı; pin ikonu ve başlığı içerir.
class _TitleRow extends StatelessWidget {
  const _TitleRow({
    required this.note,
    required this.textColor,
    this.hidePinWhenImagePresent = false,
    this.imageBytes,
  });

  final Note note;
  final Color textColor;
  final bool hidePinWhenImagePresent;
  final Uint8List? imageBytes;

  @override
  Widget build(BuildContext context) {
    final showPin = hidePinWhenImagePresent
        ? (note.isPinned && imageBytes == null)
        : note.isPinned;

    return Row(
      children: [
        if (showPin) ...[
          const Icon(
            Icons.push_pin_rounded,
            size: 14,
            color: Colors.deepPurple,
          ),
          const SizedBox(width: 4),
        ],
        Expanded(
          child: Text(
            note.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: textColor,
            ),
          ),
        ),
      ],
    );
  }
}

/// Medya ve AI rozet satırı.
class _BadgeRow extends StatelessWidget {
  const _BadgeRow({required this.note});

  final Note note;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 4,
      runSpacing: 2,
      children: [
        if (note.hasAudio)
          _Badge(
            icon: Icons.graphic_eq_rounded,
            label: '${note.audios.length} Ses',
            color: Colors.purple,
          ),
        if (note.hasDocuments)
          _Badge(
            icon: Icons.attach_file_rounded,
            label: '${note.documents.length} Belge',
            color: Colors.blue,
          ),
        if (note.hasVideos)
          _Badge(
            icon: Icons.videocam_rounded,
            label: '${note.videos.length} Video',
            color: Colors.red,
          ),
        if (note.hasLocation)
          const _Badge(
            icon: Icons.location_on_rounded,
            label: 'Konum',
            color: Colors.green,
          ),
        if (note.hasReminder)
          _Badge(
            icon: Icons.alarm_rounded,
            label: DateFormat(
              'd MMM HH:mm',
              'tr_TR',
            ).format(note.reminderDateTime!),
            color: note.isReminderExpired ? Colors.grey : Colors.amber,
          ),
        if (note.hasAiIndex)
          const _Badge(
            icon: Icons.auto_awesome_rounded,
            label: 'AI',
            color: Colors.teal,
          ),
      ],
    );
  }
}

/// Tekil rozet.
class _Badge extends StatelessWidget {
  const _Badge({required this.icon, required this.label, required this.color});

  final IconData icon;
  final String label;
  final MaterialColor color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10, color: color.shade700),
          const SizedBox(width: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.bold,
              color: color.shade700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Silme ikonu butonu.
class _DeleteButton extends StatelessWidget {
  const _DeleteButton({
    required this.secondaryTextColor,
    required this.onDelete,
  });

  final Color secondaryTextColor;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(Icons.delete_outline, size: 18, color: secondaryTextColor),
      onPressed: onDelete,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(),
    );
  }
}
