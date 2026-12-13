import 'package:material_ui/material_ui.dart';

import 'mat_transparent.dart';

/// Shows a dialog to rename a media item and returns the trimmed new name, or null if canceled.
Future<String?> showRenameItemDialog({
  required BuildContext context,
  required String title,
  required String labelText,
  required String initialValue,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _RenameItemDialog(
      title: title,
      labelText: labelText,
      initialValue: initialValue,
    ),
  );
}

class _RenameItemDialog extends StatefulWidget {
  final String title;
  final String labelText;
  final String initialValue;

  const _RenameItemDialog({
    required this.title,
    required this.labelText,
    required this.initialValue,
  });

  @override
  State<_RenameItemDialog> createState() => _RenameItemDialogState();
}

class _RenameItemDialogState extends State<_RenameItemDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmed = _controller.text.trim();
    Navigator.pop(context, trimmed.isEmpty ? null : trimmed);
  }

  @override
  Widget build(BuildContext context) {
    return MatTransparentAlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: InputDecoration(labelText: widget.labelText),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        ElevatedButton(onPressed: _submit, child: const Text('Kaydet')),
      ],
    );
  }
}
