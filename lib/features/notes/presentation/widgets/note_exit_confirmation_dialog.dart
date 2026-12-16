import 'package:material_ui/material_ui.dart';

import '../../../../widgets/mat_transparent.dart';

Future<String?> showNoteExitConfirmationDialog(BuildContext context) {
  return showDialog<String>(
    context: context,
    builder: (ctx) => MatTransparentAlertDialog(
      title: const Row(
        children: [
          Icon(Icons.save_outlined, color: Colors.amber),
          SizedBox(width: 8),
          Text(
            'Değişiklikleri Kaydet?',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ],
      ),
      content: const Text(
        'Kaydedilmemiş değişiklikleriniz var. Çıkmadan önce kaydetmek ister misiniz?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, 'cancel'),
          child: Text(
            'Vazgeç',
            style: TextStyle(
              color: Theme.of(ctx).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, 'discard'),
          child: const Text(
            'Kaydetmeden Çık',
            style: TextStyle(color: Colors.redAccent),
          ),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.teal,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: () => Navigator.pop(ctx, 'save'),
          child: const Text('Kaydet ve Çık'),
        ),
      ],
    ),
  );
}
