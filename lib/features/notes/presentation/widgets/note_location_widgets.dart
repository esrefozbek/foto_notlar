import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../widgets/glass_popup_menu.dart';
import '../../domain/entities/note.dart';

void showNoteLocationDetailsSheet({
  required BuildContext context,
  required ThemeData dialogTheme,
  required LocationItem location,
  required VoidCallback onOpenInMaps,
}) {
  String formatValue(double? value, String suffix) =>
      value == null ? '—' : '${value.toStringAsFixed(1)}$suffix';

  Widget detailRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 110,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: dialogTheme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );

  showModalBottomSheet<void>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => Theme(
      data: dialogTheme,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.location_on_rounded, color: Colors.green),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Konum ayrıntıları',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: dialogTheme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                location.displayName,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Divider(height: 20),
              detailRow('Enlem', location.latitude.toStringAsFixed(7)),
              detailRow('Boylam', location.longitude.toStringAsFixed(7)),
              detailRow('Doğruluk', formatValue(location.accuracy, ' m')),
              detailRow('İrtifa', formatValue(location.altitude, ' m')),
              detailRow(
                'Yön',
                location.heading == null
                    ? '—'
                    : '${location.heading!.toStringAsFixed(0)}°',
              ),
              detailRow(
                'Hız',
                location.speed == null
                    ? '—'
                    : '${(location.speed! * 3.6).toStringAsFixed(1)} km/s',
              ),
              detailRow(
                'Alınma zamanı',
                location.capturedAt == null
                    ? '—'
                    : DateFormat(
                        'd MMMM yyyy, HH:mm:ss',
                        'tr_TR',
                      ).format(location.capturedAt!),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    onOpenInMaps();
                  },
                  icon: const Icon(Icons.map_outlined, size: 18),
                  label: const Text('Google Maps\'te Aç'),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.green,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class NoteLocationCard extends StatelessWidget {
  const NoteLocationCard({
    super.key,
    required this.location,
    required this.isSelected,
    required this.selectionMode,
    required this.selectionIndicator,
    required this.overlayTheme,
    required this.onTap,
    required this.onLongPress,
    required this.onOpenInMaps,
    required this.onShowDetails,
    required this.onShare,
    required this.onEdit,
    required this.onTransfer,
    required this.onDelete,
  });

  final LocationItem location;
  final bool isSelected;
  final bool selectionMode;
  final Widget selectionIndicator;
  final ThemeData overlayTheme;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final VoidCallback onOpenInMaps;
  final VoidCallback onShowDetails;
  final VoidCallback onShare;
  final VoidCallback onEdit;
  final VoidCallback onTransfer;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final metaParts = <String>[
      '${location.latitude.toStringAsFixed(5)}, ${location.longitude.toStringAsFixed(5)}',
      if (location.accuracy != null) '±${location.accuracy!.toStringAsFixed(0)} m',
      if (location.altitude != null) '${location.altitude!.toStringAsFixed(0)} m rakım',
    ];
    final primary = Theme.of(context).colorScheme.primary;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isSelected
                ? primary.withValues(alpha: 0.12)
                : Colors.green.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected ? primary : Colors.green.withValues(alpha: 0.3),
              width: isSelected ? 1.6 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.green,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.location_on_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      location.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      metaParts.join(' • '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (selectionMode)
                selectionIndicator
              else
                Theme(
                  data: overlayTheme,
                  child: GlassPopupMenuButton<String>(
                    icon: Icon(
                      Icons.more_vert,
                      size: 20,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    clipBehavior: Clip.antiAlias,
                    onSelected: (value) {
                      switch (value) {
                        case 'open':
                          onOpenInMaps();
                        case 'details':
                          onShowDetails();
                        case 'share':
                          onShare();
                        case 'edit':
                          onEdit();
                        case 'transfer':
                          onTransfer();
                        case 'delete':
                          onDelete();
                      }
                    },
                    itemBuilder: (ctx) => const [
                      PopupMenuItem(
                        value: 'open',
                        child: Row(
                          children: [
                            Icon(Icons.map_outlined, size: 18),
                            SizedBox(width: 8),
                            Text('Aç'),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'details',
                        child: Row(
                          children: [
                            Icon(Icons.info_outline_rounded, size: 18),
                            SizedBox(width: 8),
                            Text('Ayrıntılar'),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'share',
                        child: Row(
                          children: [
                            Icon(Icons.share_outlined, size: 18),
                            SizedBox(width: 8),
                            Text('Paylaş'),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'edit',
                        child: Row(
                          children: [
                            Icon(Icons.edit_location_alt_outlined, size: 18),
                            SizedBox(width: 8),
                            Text('Düzenle'),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'transfer',
                        child: Row(
                          children: [
                            Icon(Icons.drive_file_move_outlined, size: 18),
                            SizedBox(width: 8),
                            Text('Başka Nota Kopyala / Taşı'),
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
                ),
            ],
          ),
        ),
      ),
    );
  }
}
