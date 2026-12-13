import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../widgets/mat_transparent.dart';

class CustomPhotoSizeDialog extends StatefulWidget {
  const CustomPhotoSizeDialog({
    super.key,
    required this.initialWidth,
    required this.initialHeight,
  });

  final int initialWidth;
  final int initialHeight;

  @override
  State<CustomPhotoSizeDialog> createState() => _CustomPhotoSizeDialogState();
}

class _CustomPhotoSizeDialogState extends State<CustomPhotoSizeDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _widthController;
  late final TextEditingController _heightController;

  @override
  void initState() {
    super.initState();
    _widthController = TextEditingController(text: '${widget.initialWidth}');
    _heightController = TextEditingController(text: '${widget.initialHeight}');
  }

  @override
  void dispose() {
    _widthController.dispose();
    _heightController.dispose();
    super.dispose();
  }

  String? _validateDimension(String? value) {
    final dimension = int.tryParse(value ?? '');
    if (dimension == null || dimension < 72 || dimension > 512) {
      return '72–512 px girin';
    }
    return null;
  }

  void _apply() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(context, (
      width: int.parse(_widthController.text),
      height: int.parse(_heightController.text),
    ));
  }

  @override
  Widget build(BuildContext context) => MatTransparentAlertDialog(
    title: const Text('Özel fotoğraf ölçüsü'),
    content: Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Genişlik ve yükseklik 72–512 px arasında olmalı. '
            'Bu ayar dosyayı değil, not içindeki görünümü değiştirir.',
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _widthController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Genişlik',
                    suffixText: 'px',
                  ),
                  validator: _validateDimension,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _heightController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Yükseklik',
                    suffixText: 'px',
                  ),
                  validator: _validateDimension,
                ),
              ),
            ],
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('İptal'),
      ),
      FilledButton(onPressed: _apply, child: const Text('Uygula')),
    ],
  );
}
