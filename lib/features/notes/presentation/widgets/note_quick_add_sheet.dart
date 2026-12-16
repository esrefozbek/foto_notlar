import 'package:material_ui/material_ui.dart';

import '../../../../widgets/mat_transparent.dart';

Future<String?> showNoteQuickAddSheet({
  required BuildContext context,
  required ThemeData overlayTheme,
}) {
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: Colors.transparent,
    elevation: 0,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => MatTransparentSheet(
      radius: 20,
      child: Theme(
        data: overlayTheme,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: 16.0,
              horizontal: 8.0,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Nota Ekle',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                    color: overlayTheme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 16,
                  runSpacing: 16,
                  alignment: WrapAlignment.center,
                  children: [
                    _NoteAddOption(
                      icon: Icons.mic_rounded,
                      label: 'Ses',
                      color: overlayTheme.colorScheme.primary,
                      textColor: overlayTheme.colorScheme.onSurface,
                      onTap: () => Navigator.pop(ctx, 'audio'),
                    ),
                    _NoteAddOption(
                      icon: Icons.videocam_rounded,
                      label: 'Video',
                      color: Colors.deepPurpleAccent,
                      textColor: overlayTheme.colorScheme.onSurface,
                      onTap: () => Navigator.pop(ctx, 'video'),
                    ),
                    _NoteAddOption(
                      icon: Icons.attach_file_rounded,
                      label: 'Belge',
                      color: Colors.blueAccent,
                      textColor: overlayTheme.colorScheme.onSurface,
                      onTap: () => Navigator.pop(ctx, 'document'),
                    ),
                    _NoteAddOption(
                      icon: Icons.camera_alt_rounded,
                      label: 'Foto',
                      color: Colors.deepOrangeAccent,
                      textColor: overlayTheme.colorScheme.onSurface,
                      onTap: () => Navigator.pop(ctx, 'image'),
                    ),
                    _NoteAddOption(
                      icon: Icons.location_on_rounded,
                      label: 'Konum',
                      color: Colors.green,
                      textColor: overlayTheme.colorScheme.onSurface,
                      onTap: () => Navigator.pop(ctx, 'location'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _NoteAddOption extends StatelessWidget {
  const _NoteAddOption({
    required this.icon,
    required this.label,
    required this.color,
    required this.textColor,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color textColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.all(8.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 28),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: textColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
