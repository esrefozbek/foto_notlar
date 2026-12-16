import 'package:material_ui/material_ui.dart';

import '../../../../widgets/mat_transparent.dart';
import '../../../../widgets/note_file_image.dart';

Future<String?> showNoteCoverThumbnailDialog({
  required BuildContext context,
  required List<String> candidates,
  required String? currentCoverPath,
  required String? fallbackFirstImagePath,
}) {
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => MatTransparentAlertDialog(
      title: const Text('Not kapağını seç'),
      content: SizedBox(
        width: 360,
        child: GridView.builder(
          shrinkWrap: true,
          itemCount: candidates.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
          ),
          itemBuilder: (context, index) {
            final path = candidates[index];
            final isSelected =
                path == currentCoverPath ||
                (currentCoverPath == null &&
                    path == (fallbackFirstImagePath ?? candidates.first));
            return InkWell(
              onTap: () => Navigator.pop(dialogContext, path),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: NoteFileImage(path: path, fit: BoxFit.cover),
                  ),
                  if (isSelected)
                    const Align(
                      alignment: Alignment.topRight,
                      child: Padding(
                        padding: EdgeInsets.all(4),
                        child: Icon(Icons.check_circle, color: Colors.white),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('İptal'),
        ),
      ],
    ),
  );
}

Future<void> showNoteBackgroundMenuSheet({
  required BuildContext context,
  required ThemeData menuTheme,
  required bool hasBackgroundImage,
  required VoidCallback onChooseImage,
  required VoidCallback onRemoveImage,
  required VoidCallback onOpenAppearance,
}) {
  return showModalBottomSheet<void>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => Theme(
      data: menuTheme,
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 38,
              height: 4,
              margin: const EdgeInsets.only(top: 10, bottom: 6),
              decoration: BoxDecoration(
                color: menuTheme.colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.35,
                ),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.wallpaper_outlined),
              title: Text(
                hasBackgroundImage
                    ? 'Arka plan resmini değiştir'
                    : 'Arka plan resmi seç',
              ),
              subtitle: const Text('Ekli medyadan veya telefondan'),
              onTap: () {
                Navigator.pop(ctx);
                onChooseImage();
              },
            ),
            if (hasBackgroundImage)
              ListTile(
                leading: const Icon(Icons.hide_image_outlined),
                title: const Text('Arka plan resmini kaldır'),
                onTap: () {
                  Navigator.pop(ctx);
                  onRemoveImage();
                },
              ),
            ListTile(
              leading: const Icon(Icons.tune_rounded),
              title: const Text('Arka plan görünümü'),
              subtitle: const Text(
                'Opaklık, kadraj, yakınlaştırma ve efektler',
              ),
              onTap: () {
                Navigator.pop(ctx);
                onOpenAppearance();
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    ),
  );
}

Future<String?> showNoteBackgroundImagePickerDialog({
  required BuildContext context,
  required List<String> candidates,
  required String? currentBackgroundPath,
  required Future<String?> Function() onPickFromPhone,
}) {
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => MatTransparentAlertDialog(
      title: const Text('Arka plan resmi seç'),
      content: SizedBox(
        width: 360,
        height: candidates.isEmpty ? 72 : 280,
        child: candidates.isEmpty
            ? const Center(
                child: Text('Bu nota henüz fotoğraf veya video eklenmemiş.'),
              )
            : GridView.builder(
                shrinkWrap: true,
                itemCount: candidates.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                ),
                itemBuilder: (context, index) {
                  final path = candidates[index];
                  return InkWell(
                    onTap: () => Navigator.pop(dialogContext, path),
                    borderRadius: BorderRadius.circular(10),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: NoteFileImage(path: path, fit: BoxFit.cover),
                        ),
                        if (path == currentBackgroundPath)
                          const Align(
                            alignment: Alignment.topRight,
                            child: Padding(
                              padding: EdgeInsets.all(4),
                              child: Icon(
                                Icons.check_circle_rounded,
                                color: Colors.white,
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () async {
            final path = await onPickFromPhone();
            if (path != null && dialogContext.mounted) {
              Navigator.pop(dialogContext, path);
            }
          },
          icon: const Icon(Icons.photo_library_outlined),
          label: const Text('Telefondan seç'),
        ),
        if (currentBackgroundPath != null)
          TextButton(
            onPressed: () =>
                Navigator.pop(dialogContext, '__disable_background__'),
            child: const Text('Arka plan resmini kaldır'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Vazgeç'),
        ),
      ],
    ),
  );
}
