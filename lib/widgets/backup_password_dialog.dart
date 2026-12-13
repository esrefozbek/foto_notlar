import 'package:material_ui/material_ui.dart';

import '../services/notes_backup_service.dart';
import 'mat_transparent.dart';

class BackupPasswordDialog extends StatefulWidget {
  const BackupPasswordDialog({super.key, required this.confirmPassword});

  final bool confirmPassword;

  @override
  State<BackupPasswordDialog> createState() => _BackupPasswordDialogState();
}

class _BackupPasswordDialogState extends State<BackupPasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmationController = TextEditingController();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmationController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(context, _passwordController.text);
  }

  @override
  Widget build(BuildContext context) {
    return MatTransparentAlertDialog(
      title: Text(
        widget.confirmPassword
            ? 'Şifreli yedek oluştur'
            : 'Yedek parolasını gir',
      ),
      content: SizedBox(
        width: 380,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  autofocus: true,
                  textInputAction: widget.confirmPassword
                      ? TextInputAction.next
                      : TextInputAction.done,
                  onFieldSubmitted: (_) {
                    if (!widget.confirmPassword) _submit();
                  },
                  decoration: InputDecoration(
                    labelText: 'Parola',
                    suffixIcon: IconButton(
                      tooltip: _obscurePassword
                          ? 'Parolayı göster'
                          : 'Parolayı gizle',
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                      onPressed: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Parola gerekli.';
                    }
                    if (widget.confirmPassword &&
                        value.length <
                            NotesBackupService.minimumPasswordLength) {
                      return 'En az ${NotesBackupService.minimumPasswordLength} karakter girin.';
                    }
                    return null;
                  },
                ),
                if (widget.confirmPassword) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _confirmationController,
                    obscureText: _obscurePassword,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _submit(),
                    decoration: const InputDecoration(
                      labelText: 'Parolayı tekrar girin',
                    ),
                    validator: (value) {
                      if (value != _passwordController.text) {
                        return 'Parolalar eşleşmiyor.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Parola yedek dosyasında saklanmaz. Unutursanız yedeği açmak mümkün olmaz.',
                    style: TextStyle(fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('İptal'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(widget.confirmPassword ? 'Yedekle' : 'Devam'),
        ),
      ],
    );
  }
}
