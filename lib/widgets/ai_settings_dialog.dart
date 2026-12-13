import 'package:material_ui/material_ui.dart';

import '../services/ai_service.dart';
import '../services/note_storage.dart';
import 'mat_transparent.dart';

/// Yapay zeka ayarları penceresi.
///
/// Bölümler önem sırasına göre dizilir:
/// 1. Bağlantı (sağlayıcı + anahtar + model + test)
/// 2. Analiz ayarları (prompt + etiket sayısı)
/// 3. İndeksleme (tüm notları tara)
/// 4. Çevrimdışı yedek (sözlük güncelleme)
///
/// Geniş ekranlarda bağlantı solda, diğer bölümler sağda iki sütun olur.
class AiSettingsDialog extends StatefulWidget {
  const AiSettingsDialog({super.key});

  @override
  State<AiSettingsDialog> createState() => _AiSettingsDialogState();
}

enum _AiConnectionStatus { unknown, ready, quota, error, noKey }

class _AiSettingsDialogState extends State<AiSettingsDialog> {
  final TextEditingController _apiKeyController = TextEditingController();
  final TextEditingController _customPromptController = TextEditingController();
  final TextEditingController _modelController = TextEditingController();
  final TextEditingController _folderController = TextEditingController();

  String _providerId = 'gemini';
  int _keywordCount = 15;
  String _selectedModel = AiService.defaultModelId;
  bool _obscureKey = true;

  _AiConnectionStatus _connectionStatus = _AiConnectionStatus.unknown;
  String _testMessage = '';
  bool _isTesting = false;

  bool _isLoading = true;
  bool _isIndexing = false;
  int _indexedCount = 0;
  int _totalToIndex = 0;
  String _statusMessage = '';
  bool _notesWereUpdated = false;

  AiProviderPreset get _preset => AiService.getProvider(_providerId);

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    _customPromptController.dispose();
    _modelController.dispose();
    _folderController.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    final providerId = await AiService.getProviderId();
    final prompt = await AiService.getCustomPrompt();
    final keywordCount = await AiService.getKeywordCount();
    final key = await AiService.getApiKey(providerId: providerId);
    final model = await AiService.getModelId(providerId: providerId);
    final folder = await AiService.getFolderId(providerId: providerId);

    if (!mounted) return;
    setState(() {
      _providerId = providerId;
      _apiKeyController.text = key ?? '';
      _customPromptController.text = prompt ?? '';
      _keywordCount = keywordCount;
      _selectedModel = model;
      _modelController.text = model;
      _folderController.text = folder ?? '';
      _connectionStatus = (key == null || key.isEmpty)
          ? _AiConnectionStatus.noKey
          : _AiConnectionStatus.unknown;
      _isLoading = false;
    });
  }

  /// Sağlayıcı değişince o sağlayıcının anahtar/model bilgilerini yükler.
  Future<void> _switchProvider(String providerId) async {
    await AiService.setProviderId(providerId);
    final key = await AiService.getApiKey(providerId: providerId);
    final model = await AiService.getModelId(providerId: providerId);
    final folder = await AiService.getFolderId(providerId: providerId);

    if (!mounted) return;
    setState(() {
      _providerId = providerId;
      _apiKeyController.text = key ?? '';
      _selectedModel = model;
      _modelController.text = model;
      _folderController.text = folder ?? '';
      _connectionStatus = (key == null || key.isEmpty)
          ? _AiConnectionStatus.noKey
          : _AiConnectionStatus.unknown;
      _testMessage = '';
    });
  }

  // ── API Anahtarı ─────────────────────────────────────────────────────────
  Future<void> _saveKey() async {
    final key = _apiKeyController.text.trim();
    try {
      if (key.isEmpty) {
        await AiService.removeApiKey(providerId: _providerId);
      } else {
        await AiService.setApiKey(key, providerId: _providerId);
      }
    } catch (_) {
      if (mounted) {
        _showSnack('Güvenli depoya erişilemedi; işlem tamamlanmadı.');
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      _connectionStatus = key.isEmpty
          ? _AiConnectionStatus.noKey
          : _AiConnectionStatus.unknown;
      _testMessage = '';
    });
    _showSnack(
      key.isEmpty ? 'API anahtarı silindi.' : 'API anahtarı kaydedildi! ✨',
    );
  }

  Future<void> _clearKey() async {
    try {
      await AiService.removeApiKey(providerId: _providerId);
    } catch (_) {
      if (mounted) {
        _showSnack('Güvenli depoya erişilemedi; anahtar silinmedi.');
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      _apiKeyController.clear();
      _connectionStatus = _AiConnectionStatus.noKey;
      _testMessage = '';
    });
    _showSnack('API anahtarı silindi.');
  }

  Future<void> _saveFolderId() async {
    final folder = _folderController.text.trim();
    await AiService.setFolderId(folder, providerId: _providerId);
    _showSnack(
      folder.isEmpty
          ? 'Klasör kimliği silindi.'
          : 'Klasör kimliği kaydedildi! ✨',
    );
  }

  // ── Model ───────────────────────────────────────────────────────────────
  Future<void> _saveModel(String modelId) async {
    final trimmed = modelId.trim();
    if (trimmed.isEmpty) return;
    await AiService.setModelId(trimmed, providerId: _providerId);
    if (!mounted) return;
    setState(() {
      _selectedModel = trimmed;
      _modelController.text = trimmed;
    });
    _showSnack('AI modeli güncellendi! ✨');
  }

  /// Anahtarı ve modelleri gerçek bir istekle dener.
  Future<void> _testConnection() async {
    setState(() {
      _isTesting = true;
      _testMessage = 'Bağlantı deneniyor...';
    });

    final result = await AiService.testConnection(providerId: _providerId);
    if (!mounted) return;

    var status = _AiConnectionStatus.error;
    if (result.ok) {
      status = _AiConnectionStatus.ready;
    } else if (result.message.contains('429') ||
        result.message.toLowerCase().contains('kota')) {
      status = _AiConnectionStatus.quota;
    } else if (result.message.contains('anahtarı kaydedin')) {
      status = _AiConnectionStatus.noKey;
    }

    // Test sırasında başka bir model çalıştıysa onu seçili yap.
    final workingModel = result.modelId;
    if (workingModel != null && workingModel != _selectedModel) {
      await AiService.setModelId(workingModel, providerId: _providerId);
    }

    if (!mounted) return;
    setState(() {
      _isTesting = false;
      _connectionStatus = status;
      _testMessage = result.message;
      if (workingModel != null) {
        _selectedModel = workingModel;
        _modelController.text = workingModel;
      }
    });
  }

  // ── Prompt ve etiket sayısı ─────────────────────────────────────────────
  Future<void> _saveCustomPrompt() async {
    final prompt = _customPromptController.text.trim();
    if (prompt.isEmpty) {
      await AiService.removeCustomPrompt();
    } else {
      await AiService.setCustomPrompt(prompt);
    }
    _showSnack('Özel prompt kaydedildi! ✨');
  }

  Future<void> _saveKeywordCount(int count) async {
    await AiService.setKeywordCount(count);
    if (!mounted) return;
    setState(() => _keywordCount = count);
  }

  // ── Çevrimdışı model ────────────────────────────────────────────────────
  Future<void> _updateOfflineModel() async {
    setState(
      () => _statusMessage = 'Çevrimdışı model sözlüğü güncelleniyor...',
    );
    final success = await AiService.updateOfflineModel();
    if (!mounted) return;
    setState(() {
      _statusMessage = success
          ? '✅ Çevrimdışı AI modeli başarıyla güncellendi!'
          : '❌ Güncelleme sırasında hata oluştu.';
    });
  }

  // ── Toplu indeksleme ────────────────────────────────────────────────────
  Future<void> _indexAllNotes() async {
    final notes = await NoteStorage.loadNotes();
    if (!mounted) return;

    if (notes.isEmpty) {
      setState(() => _statusMessage = 'İndekslenecek not bulunamadı.');
      return;
    }

    // Maliyet uyarısı: kaç not, kaç istek.
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => MatTransparentAlertDialog(
        title: const Text('Tüm notlar indekslensin mi?'),
        content: Text(
          '${notes.length} not yeniden analiz edilecek.\n\n'
          'Tahmini istek sayısı: ~${notes.length} '
          '(+ model yedeği denenirse birkaç istek daha).\n'
          'Bu işlem ücretsiz kotanızı tüketebilir ve not sayısına göre '
          'birkaç dakika sürebilir.',
          style: const TextStyle(fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('İndeksle'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() {
      _isIndexing = true;
      _indexedCount = 0;
      _totalToIndex = notes.length;
      _statusMessage = 'Notlar analiz ediliyor...';
    });

    final summary = await AiService.indexAllNotes(
      notes: notes,
      onProgress: (current, total) {
        if (!mounted) return;
        setState(() {
          _indexedCount = current;
          _totalToIndex = total;
        });
      },
    );

    await NoteStorage.saveNotes(notes);
    _notesWereUpdated = true;

    if (!mounted) return;
    setState(() {
      _isIndexing = false;
      if (summary.online == 0 && summary.offline > 0) {
        _statusMessage =
            '⚠️ Tüm notlar çevrimdışı indekslendi (${summary.offline} not). '
            '${_preset.label} kotası dolmuş olabilir; bağlantı testini '
            'deneyin.';
      } else if (summary.offline > 0) {
        _statusMessage =
            '✅ ${summary.online} not AI ile, '
            '${summary.offline} not çevrimdışı indekslendi.';
      } else {
        _statusMessage =
            '✅ Tüm notlar AI ile indekslendi (${summary.online} not).';
      }
    });
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  // ── Görünüm ─────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isWide = MediaQuery.sizeOf(context).width >= 900;

    return MatTransparentAlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      scrollable: true,
      title: Row(
        children: [
          Icon(Icons.auto_awesome, color: theme.colorScheme.primary, size: 22),
          const SizedBox(width: 10),
          const Expanded(child: Text('Yapay Zeka Motoru')),
        ],
      ),
      content: SizedBox(
        width: isWide ? 760 : 460,
        child: _isLoading
            ? const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _buildStatusChip(),
                      const Spacer(),
                      Flexible(
                        child: Text(
                          '${_preset.label} • ${_preset.kind == AiProviderKind.gemini ? 'çoklu ortam' : 'metin + görsel'}',
                          textAlign: TextAlign.end,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (isWide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: _buildConnectionSection()),
                        const SizedBox(width: 24),
                        Expanded(
                          child: Column(
                            children: [
                              _buildAnalysisSection(),
                              const _AiSectionDivider(),
                              _buildIndexSection(),
                              const _AiSectionDivider(),
                              _buildOfflineSection(),
                            ],
                          ),
                        ),
                      ],
                    )
                  else ...[
                    _buildConnectionSection(),
                    const _AiSectionDivider(),
                    _buildAnalysisSection(),
                    const _AiSectionDivider(),
                    _buildIndexSection(),
                    const _AiSectionDivider(),
                    _buildOfflineSection(),
                  ],
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, _notesWereUpdated),
          child: const Text('Kapat'),
        ),
      ],
    );
  }

  Widget _buildConnectionSection() {
    final theme = Theme.of(context);

    return _AiSettingsSection(
      icon: Icons.key_rounded,
      title: 'Bağlantı',
      subtitle: _preset.description,
      children: [
        DropdownButtonFormField<String>(
          key: ValueKey('provider-$_providerId'),
          initialValue: _providerId,
          isDense: true,
          decoration: InputDecoration(
            labelText: 'Sağlayıcı',
            prefixIcon: const Icon(Icons.hub_rounded, size: 20),
            isDense: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
          items: AiService.providers
              .map(
                (provider) => DropdownMenuItem(
                  value: provider.id,
                  child: Text(
                    provider.label,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              )
              .toList(),
          onChanged: (value) {
            if (value == null) return;
            _switchProvider(value);
          },
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _apiKeyController,
          obscureText: _obscureKey,
          style: const TextStyle(fontSize: 12),
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: 'API anahtarı',
            hintText: _preset.keyHint,
            isDense: true,
            prefixIcon: const Icon(Icons.vpn_key_rounded, size: 20),
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: _obscureKey ? 'Göster' : 'Gizle',
                  icon: Icon(
                    _obscureKey
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 18,
                  ),
                  onPressed: () => setState(() => _obscureKey = !_obscureKey),
                ),
                IconButton(
                  tooltip: 'Kaydet',
                  icon: Icon(
                    Icons.save_rounded,
                    size: 18,
                    color: theme.colorScheme.primary,
                  ),
                  onPressed: _saveKey,
                ),
              ],
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        if (_preset.requiresFolderId) ...[
          const SizedBox(height: 10),
          TextField(
            controller: _folderController,
            style: const TextStyle(fontSize: 12),
            decoration: InputDecoration(
              labelText: 'Klasör kimliği (folder ID)',
              hintText: 'b1g...',
              isDense: true,
              prefixIcon: const Icon(Icons.folder_rounded, size: 20),
              suffixIcon: IconButton(
                tooltip: 'Kaydet',
                icon: Icon(
                  Icons.save_rounded,
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
                onPressed: _saveFolderId,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
        const SizedBox(height: 10),
        if (_preset.kind == AiProviderKind.gemini)
          DropdownButtonFormField<String>(
            key: ValueKey('model-$_providerId-$_selectedModel'),
            initialValue: _selectedModel,
            isDense: true,
            decoration: InputDecoration(
              labelText: 'Model',
              prefixIcon: const Icon(Icons.memory_rounded, size: 20),
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            items: AiService.geminiModels
                .map(
                  (model) => DropdownMenuItem(
                    value: model.id,
                    child: Text(
                      model.label,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                )
                .toList(),
            onChanged: (value) {
              if (value == null) return;
              _saveModel(value);
            },
          )
        else ...[
          TextField(
            controller: _modelController,
            style: const TextStyle(fontSize: 12),
            onSubmitted: _saveModel,
            decoration: InputDecoration(
              labelText: 'Model kimliği',
              hintText: _preset.defaultModel,
              isDense: true,
              prefixIcon: const Icon(Icons.memory_rounded, size: 20),
              suffixIcon: IconButton(
                tooltip: 'Modeli kaydet',
                icon: Icon(
                  Icons.save_rounded,
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
                onPressed: () => _saveModel(_modelController.text),
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          if (_preset.suggestedModels.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: _preset.suggestedModels
                  .map(
                    (model) => ActionChip(
                      label: Text(model, style: const TextStyle(fontSize: 10)),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _saveModel(model),
                    ),
                  )
                  .toList(),
            ),
          ],
        ],
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: FilledButton.tonalIcon(
                icon: _isTesting
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.wifi_tethering_rounded, size: 18),
                label: const Text(
                  'Bağlantıyı test et',
                  style: TextStyle(fontSize: 12),
                ),
                onPressed: _isTesting ? null : _testConnection,
              ),
            ),
            if (_apiKeyController.text.trim().isNotEmpty) ...[
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Anahtarı sil',
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 20,
                  color: theme.colorScheme.error,
                ),
                onPressed: _clearKey,
              ),
            ],
          ],
        ),
        if (_testMessage.isNotEmpty) ...[
          const SizedBox(height: 8),
          _buildMessageBox(_testMessage),
        ],
        const SizedBox(height: 6),
        Text(
          _preset.kind == AiProviderKind.gemini
              ? 'Ücretsiz kotalar model başına ayrı işler. 429 hatası alırsan '
                    'başka bir model seçip tekrar test et.'
              : 'OpenRouter tek anahtarla DeepSeek, Qwen ve Kimi gibi '
                    ':free modelleri sunar. Yandex için klasör kimliği '
                    'gerekir. Groq cömert bir ücretsiz katman sağlar.',
          style: TextStyle(
            fontSize: 10.5,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildAnalysisSection() {
    final theme = Theme.of(context);

    return _AiSettingsSection(
      icon: Icons.tune_rounded,
      title: 'Analiz ayarları',
      subtitle: 'Özel komut ve etiket sayısı',
      children: [
        TextField(
          controller: _customPromptController,
          maxLines: 3,
          style: const TextStyle(fontSize: 12),
          decoration: InputDecoration(
            hintText: 'Örn: Sadece belgedeki tarihleri ve tutarları bul...',
            hintStyle: const TextStyle(fontSize: 11),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Text(
              'Etiket sayısı: ',
              style: TextStyle(
                fontSize: 12,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            Text(
              '$_keywordCount',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.primary,
              ),
            ),
            const Spacer(),
            TextButton.icon(
              icon: const Icon(Icons.save_rounded, size: 16),
              label: const Text(
                'Promptu kaydet',
                style: TextStyle(fontSize: 12),
              ),
              onPressed: _saveCustomPrompt,
            ),
          ],
        ),
        Slider(
          value: _keywordCount.toDouble(),
          min: 5,
          max: 100,
          divisions: 95,
          label: '$_keywordCount etiket',
          onChanged: (value) => setState(() => _keywordCount = value.round()),
          onChangeEnd: (value) => _saveKeywordCount(value.round()),
        ),
      ],
    );
  }

  Widget _buildIndexSection() {
    final theme = Theme.of(context);

    return _AiSettingsSection(
      icon: Icons.auto_awesome_rounded,
      title: 'İndeksleme',
      subtitle: 'Mevcut notları yeniden analiz eder',
      children: [
        if (_isIndexing) ...[
          LinearProgressIndicator(
            value: _totalToIndex > 0 ? _indexedCount / _totalToIndex : null,
          ),
          const SizedBox(height: 8),
          Text(
            'İşleniyor: $_indexedCount / $_totalToIndex',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.primary,
            ),
          ),
        ] else
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              icon: const Icon(Icons.auto_awesome, size: 18),
              label: const Text('Tüm Notları İndeksle'),
              onPressed: _indexAllNotes,
            ),
          ),
        if (_statusMessage.isNotEmpty) ...[
          const SizedBox(height: 10),
          _buildMessageBox(_statusMessage),
        ],
      ],
    );
  }

  Widget _buildOfflineSection() {
    return _AiSettingsSection(
      icon: Icons.cloud_download_outlined,
      title: 'Çevrimdışı yedek',
      subtitle: 'İnternet yokken kullanılan sözlük',
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            icon: const Icon(Icons.cloud_download_outlined, size: 18),
            label: const Text(
              'Çevrimdışı modeli güncelle',
              style: TextStyle(fontSize: 12),
            ),
            onPressed: _updateOfflineModel,
          ),
        ),
      ],
    );
  }

  Widget _buildStatusChip() {
    final theme = Theme.of(context);
    final (
      Color color,
      IconData icon,
      String label,
    ) = switch (_connectionStatus) {
      _AiConnectionStatus.ready => (
        Colors.green,
        Icons.check_circle_rounded,
        'Bağlantı hazır',
      ),
      _AiConnectionStatus.quota => (
        Colors.orange,
        Icons.speed_rounded,
        'Kota dolu',
      ),
      _AiConnectionStatus.error => (
        Colors.red,
        Icons.error_outline_rounded,
        'Bağlantı hatası',
      ),
      _AiConnectionStatus.noKey => (
        theme.colorScheme.onSurfaceVariant,
        Icons.key_off_rounded,
        'Anahtar yok • çevrimdışı',
      ),
      _AiConnectionStatus.unknown => (
        theme.colorScheme.primary,
        Icons.help_outline_rounded,
        'Test edilmedi',
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageBox(String message) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(message, style: const TextStyle(fontSize: 11)),
    );
  }
}

/// Başlık + açıklama + içerikten oluşan ayar bölümü.
class _AiSettingsSection extends StatelessWidget {
  const _AiSettingsSection({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.children,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 18, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(left: 26, top: 2),
          child: Text(
            subtitle,
            style: TextStyle(
              fontSize: 11,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(height: 10),
        ...children,
      ],
    );
  }
}

class _AiSectionDivider extends StatelessWidget {
  const _AiSectionDivider();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 14),
      child: Divider(height: 1),
    );
  }
}
