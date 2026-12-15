import 'package:material_ui/material_ui.dart';

import '../services/ai_prompt_library.dart';
import 'glass_popup_menu.dart';
import 'mat_transparent.dart';

class AiPromptLibraryDialog extends StatefulWidget {
  const AiPromptLibraryDialog({super.key});

  @override
  State<AiPromptLibraryDialog> createState() => _AiPromptLibraryDialogState();
}

class _AiPromptLibraryDialogState extends State<AiPromptLibraryDialog> {
  List<AiPromptTemplate> _prompts = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prompts = await AiPromptLibrary.load();
    if (!mounted) return;
    setState(() {
      _prompts = prompts;
      _loading = false;
    });
  }

  Future<void> _persist(List<AiPromptTemplate> prompts) async {
    await AiPromptLibrary.save(prompts);
    if (mounted) setState(() => _prompts = prompts);
  }

  Future<void> _edit([AiPromptTemplate? existing]) async {
    final nameController = TextEditingController(text: existing?.name ?? '');
    final contentController = TextEditingController(
      text: existing?.content ?? '',
    );
    var category = existing?.category ?? AiPromptCategory.all;
    void insertKeywordCount() {
      final value = contentController.value;
      final selection = value.selection;
      final start = selection.isValid ? selection.start : value.text.length;
      final end = selection.isValid ? selection.end : value.text.length;
      final token = AiPromptLibrary.keywordCountPlaceholder;
      final text = value.text.replaceRange(start, end, token);
      contentController.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: start + token.length),
      );
    }

    final result = await showDialog<AiPromptTemplate>(
      context: context,
      builder: (dialogContext) => Theme(
        data: _promptLibraryTheme(dialogContext),
        child: StatefulBuilder(
          builder: (context, setDialogState) => MatTransparentAlertDialog(
            title: Text(existing == null ? 'Yeni prompt' : 'Prompt’u düzenle'),
            content: SizedBox(
              width: 460,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'Prompt adı',
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<AiPromptCategory>(
                      initialValue: category,
                      dropdownColor: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(14),
                      decoration: const InputDecoration(
                        labelText: 'İçerik türü',
                      ),
                      items: AiPromptCategory.values
                          .map(
                            (value) => DropdownMenuItem(
                              value: value,
                              child: Text(_categoryLabel(value)),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => category = value);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: contentController,
                      minLines: 5,
                      maxLines: 9,
                      decoration: const InputDecoration(
                        labelText: 'Talimat',
                        hintText:
                            'Bu içerik türü analiz edilirken uygulanacak...',
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        TextButton.icon(
                          onPressed: insertKeywordCount,
                          icon: const Icon(Icons.tag_rounded, size: 16),
                          label: const Text('Etiket sayısı tokenı ekle'),
                        ),
                        Text(
                          'Etiket adedi otomatik uygulanır; istersen '
                          '${AiPromptLibrary.keywordCountPlaceholder} yazıp analiz ayarındaki sayıyı metne de ekleyebilirsin.',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant
                                .withValues(alpha: 0.82),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Vazgeç'),
              ),
              FilledButton(
                onPressed: () {
                  final name = nameController.text.trim();
                  final content = contentController.text.trim();
                  if (name.isEmpty || content.isEmpty) return;
                  Navigator.pop(
                    dialogContext,
                    AiPromptTemplate(
                      id:
                          existing?.id ??
                          DateTime.now().microsecondsSinceEpoch.toString(),
                      name: name,
                      content: content,
                      category: category,
                      enabled: existing?.enabled ?? true,
                    ),
                  );
                },
                child: const Text('Kaydet'),
              ),
            ],
          ),
        ),
      ),
    );
    nameController.dispose();
    contentController.dispose();
    if (result == null) return;
    final prompts = [..._prompts];
    final index = prompts.indexWhere((prompt) => prompt.id == result.id);
    if (index < 0) {
      prompts.add(result);
    } else {
      prompts[index] = result;
    }
    await _persist(prompts);
  }

  Future<void> _toggle(AiPromptTemplate prompt, bool enabled) async {
    await _persist([
      for (final item in _prompts)
        if (item.id == prompt.id)
          AiPromptTemplate(
            id: item.id,
            name: item.name,
            content: item.content,
            category: item.category,
            enabled: enabled,
          )
        else
          item,
    ]);
  }

  Future<void> _delete(AiPromptTemplate prompt) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => Theme(
        data: _promptLibraryTheme(context),
        child: MatTransparentAlertDialog(
          title: const Text('Prompt silinsin mi?'),
          content: Text('“${prompt.name}” prompt’u kütüphaneden kaldırılacak.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Sil'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      await _persist(_prompts.where((item) => item.id != prompt.id).toList());
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: _promptLibraryTheme(context),
    child: MatTransparentAlertDialog(
      title: const Text('Prompt kütüphanesi'),
      content: SizedBox(
        width: MediaQuery.sizeOf(context).width * 0.82,
        height: MediaQuery.sizeOf(context).height * 0.58,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _prompts.isEmpty
            ? const Center(
                child: Text('Henüz prompt yok. İlk prompt’unu ekleyebilirsin.'),
              )
            : ListView.separated(
                itemCount: _prompts.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final prompt = _prompts[index];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(prompt.name),
                    subtitle: Text(
                      '${_categoryLabel(prompt.category)} · ${prompt.content}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    leading: Switch(
                      value: prompt.enabled,
                      onChanged: (value) => _toggle(prompt, value),
                    ),
                    trailing: GlassPopupMenuButton<String>(
                      onSelected: (action) {
                        if (action == 'edit') _edit(prompt);
                        if (action == 'delete') _delete(prompt);
                      },
                      itemBuilder: (context) => const [
                        PopupMenuItem(value: 'edit', child: Text('Düzenle')),
                        PopupMenuItem(value: 'delete', child: Text('Sil')),
                      ],
                    ),
                  );
                },
              ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () => _edit(),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Prompt ekle'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Kapat'),
        ),
      ],
    ),
  );
}

ThemeData _promptLibraryTheme(BuildContext context) {
  final base = Theme.of(context);
  final outline = base.colorScheme.outline.withValues(alpha: 0.38);
  final shape = OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: outline),
  );
  return base.copyWith(
    inputDecorationTheme: base.inputDecorationTheme.copyWith(
      filled: true,
      fillColor: base.colorScheme.surfaceContainerHighest.withValues(
        alpha: 0.32,
      ),
      border: shape,
      enabledBorder: shape,
      focusedBorder: shape.copyWith(
        borderSide: BorderSide(color: base.colorScheme.primary, width: 1.6),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    ),
    popupMenuTheme: base.popupMenuTheme.copyWith(
      color: base.colorScheme.surfaceContainerHigh.withValues(alpha: 0.96),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: outline.withValues(alpha: 0.65)),
      ),
    ),
  );
}

String _categoryLabel(AiPromptCategory category) => switch (category) {
  AiPromptCategory.all => 'Tüm içerikler',
  AiPromptCategory.photo => 'Fotoğraf',
  AiPromptCategory.video => 'Video',
  AiPromptCategory.pdf => 'PDF',
  AiPromptCategory.audio => 'Ses',
  AiPromptCategory.textDocument => 'Metin belgesi',
};
