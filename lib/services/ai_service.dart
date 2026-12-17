import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../features/notes/data/datasources/local/note_file_storage.dart';
import '../models/note.dart';
import 'ai_prompt_library.dart';
import 'note_storage.dart';

class AiAnalysisResult {
  final String? visualSummary;
  final String? audioTranscript;
  final List<String> keywords;

  /// Sonucu üreten sağlayıcı kimliği (`gemini`, `openrouter`, `offline`...).
  final String engine;

  /// Sonucu üreten model kimliği (ör. `gemini-3.8-flash`).
  final String? engineModel;

  AiAnalysisResult({
    this.visualSummary,
    this.audioTranscript,
    this.keywords = const [],
    this.engine = 'offline',
    this.engineModel,
  });
}

/// Arayüzdeki küçük AI durum göstergesinin renk/durum bilgisi.
enum AiStatus { unknown, ready, quota, offline }

/// AI bağlantısının son bilinen durumu.
class AiStatusSnapshot {
  const AiStatusSnapshot({
    required this.status,
    required this.message,
    this.providerId = 'gemini',
    this.modelId = '',
  });

  final AiStatus status;
  final String message;
  final String providerId;
  final String modelId;

  bool get isReady => status == AiStatus.ready;
  bool get hasIssue => status == AiStatus.quota || status == AiStatus.offline;
}

/// AI sağlayıcısının istek biçimi.
enum AiProviderKind { gemini, openAiCompatible }

/// Ayarlar ekranındaki sağlayıcı tanımı.
class AiProviderPreset {
  const AiProviderPreset({
    required this.id,
    required this.label,
    required this.kind,
    required this.description,
    this.baseUrl = '',
    this.defaultModel = '',
    this.suggestedModels = const [],
    this.requiresFolderId = false,
    this.authHeader = 'bearer',
    this.keyHint = 'API anahtarı',
  });

  final String id;
  final String label;
  final AiProviderKind kind;
  final String description;
  final String baseUrl;
  final String defaultModel;
  final List<String> suggestedModels;
  final bool requiresFolderId;

  /// `bearer` (OpenAI uyumlu) veya `api-key` (Yandex).
  final String authHeader;
  final String keyHint;
}

/// AI API'lerinden dönen hataları anlamlı biçimde taşır.
class AiApiException implements Exception {
  AiApiException({
    required this.statusCode,
    required this.message,
    this.model = '',
    this.provider = '',
  });

  final int statusCode;
  final String message;
  final String model;
  final String provider;

  /// Kota (429), bulunamayan model (404) veya servis yoğunluğu (503) gibi
  /// durumlarda başka bir model denenebilir.
  bool get canRetryWithAnotherModel =>
      statusCode == 429 || statusCode == 404 || statusCode == 503;

  bool get isQuotaError => statusCode == 429;

  @override
  String toString() =>
      'AI Hatası ($provider/$model): HTTP $statusCode – $message';
}

class AiService {
  static const String _apiKeyPrefsKey = 'user_gemini_api_key';
  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage();
  static const String _offlineVocabPrefsKey = 'offline_ai_vocabulary_json';
  static const int _maxInlineImageBytes = 4 * 1024 * 1024;
  static const int _maxInlineAudioBytes = 8 * 1024 * 1024;
  static const int _maxInlineVideoBytes = 12 * 1024 * 1024;
  static const int _maxTotalInlineBytes = 18 * 1024 * 1024;
  static const int _maxInlineDocumentBytes = 10 * 1024 * 1024;
  static const String _keywordCountPrefsKey = 'ai_keyword_count';
  static const String _providerPrefsKey = 'ai_provider';

  /// Eski sürümden kalan gemini model anahtarı.
  static const String _geminiModelPrefsKey = 'ai_gemini_model';

  /// Son AI çağrısının durumu. Arayüzdeki küçük gösterge bunu dinler.
  static final ValueNotifier<AiStatusSnapshot> statusNotifier =
      ValueNotifier<AiStatusSnapshot>(
        const AiStatusSnapshot(
          status: AiStatus.unknown,
          message: 'Henüz test edilmedi',
        ),
      );

  static void _updateStatus(AiStatusSnapshot snapshot) {
    statusNotifier.value = snapshot;
  }

  /// Arayüzde kısaca gösterilecek sağlayıcı adı.
  static String providerLabelFor(String providerId) =>
      getProvider(providerId).label;

  /// Anahtar kelime üretimi için anlamsız/bağlaç sözcükler.
  static const Set<String> _stopWords = {
    'özet',
    'etiketler',
    'etiket',
    'içerik',
    'koleksiyonu',
    'başlık',
    'not',
    'bir',
    'bu',
    'şu',
    've',
    'ile',
    'için',
    'olan',
    'olarak',
    'daha',
    'çok',
    'gibi',
    'veya',
    'ama',
    'fakat',
    'ancak',
    'tüm',
    'her',
    'the',
    'and',
    'with',
    'from',
  };

  /// Ayarlar ekranında seçilebilen Gemini modelleri.
  ///
  /// Ücretsiz kotalar modele göre ayrı işlediği için biri dolduğunda
  /// diğerleri çalışmaya devam eder.
  static const List<({String id, String label})> geminiModels = [
    (id: 'gemini-3.5-flash-lite', label: 'Gemini 3.5 Flash-Lite (önerilen)'),
    (id: 'gemini-3.8-flash', label: 'Gemini 3.8 Flash (güçlü)'),
    (id: 'gemini-3.6-flash', label: 'Gemini 3.6 Flash'),
    (id: 'gemini-3.1-flash-lite', label: 'Gemini 3.1 Flash-Lite'),
    (id: 'gemini-3-flash-preview', label: 'Gemini 3 Flash (önizleme)'),
  ];

  static String get defaultModelId => geminiModels.first.id;

  /// Desteklenen tüm sağlayıcılar.
  ///
  /// Gemini dışındakiler OpenAI uyumlu `chat/completions` uç noktası kullanır;
  /// tek bir kod yoluyla DeepSeek, Qwen, Kimi, Groq ve Yandex eklenebilir.
  static const List<AiProviderPreset> providers = [
    AiProviderPreset(
      id: 'gemini',
      label: 'Google Gemini',
      kind: AiProviderKind.gemini,
      description: 'Ücretsiz kota • fotoğraf, ses, PDF ve video analizi',
      keyHint: 'Gemini API anahtarı (AIza...)',
    ),
    AiProviderPreset(
      id: 'openrouter',
      label: 'OpenRouter • ücretsiz modeller',
      kind: AiProviderKind.openAiCompatible,
      description: 'Tek anahtarla DeepSeek, Qwen, Kimi gibi :free modeller',
      baseUrl: 'https://openrouter.ai/api/v1',
      defaultModel: 'deepseek/deepseek-chat-v3-0324:free',
      suggestedModels: [
        'deepseek/deepseek-chat-v3-0324:free',
        'deepseek/deepseek-r1-0528:free',
        'qwen/qwen3-235b-a22b:free',
        'moonshotai/kimi-k2:free',
        'meta-llama/llama-3.3-70b-instruct:free',
      ],
      keyHint: 'OpenRouter anahtarı (sk-or-...)',
    ),
    AiProviderPreset(
      id: 'deepseek',
      label: 'DeepSeek',
      kind: AiProviderKind.openAiCompatible,
      description: 'Ucuz ve güçlü; ücretsiz kredi sınırlı',
      baseUrl: 'https://api.deepseek.com',
      defaultModel: 'deepseek-chat',
      suggestedModels: ['deepseek-chat', 'deepseek-reasoner'],
      keyHint: 'DeepSeek anahtarı (sk-...)',
    ),
    AiProviderPreset(
      id: 'qwen',
      label: 'Qwen • Alibaba',
      kind: AiProviderKind.openAiCompatible,
      description: 'Yeni hesaplara ücretsiz kota',
      baseUrl: 'https://dashscope-intl.aliyuncs.com/compatible-mode/v1',
      defaultModel: 'qwen-flash',
      suggestedModels: ['qwen-flash', 'qwen-plus', 'qwen-turbo'],
      keyHint: 'DashScope anahtarı (sk-...)',
    ),
    AiProviderPreset(
      id: 'kimi',
      label: 'Kimi • Moonshot',
      kind: AiProviderKind.openAiCompatible,
      description: 'Uzun bağlam; yeni hesaplara kredi',
      baseUrl: 'https://api.moonshot.ai/v1',
      defaultModel: 'kimi-k2-turbo-preview',
      suggestedModels: [
        'kimi-k2-turbo-preview',
        'kimi-k2-0905-preview',
        'moonshot-v1-8k',
      ],
      keyHint: 'Moonshot anahtarı (sk-...)',
    ),
    AiProviderPreset(
      id: 'groq',
      label: 'Groq • ücretsiz katman',
      kind: AiProviderKind.openAiCompatible,
      description: 'Çok hızlı Llama modelleri, cömert ücretsiz katman',
      baseUrl: 'https://api.groq.com/openai/v1',
      defaultModel: 'llama-3.3-70b-versatile',
      suggestedModels: ['llama-3.3-70b-versatile', 'llama-3.1-8b-instant'],
      keyHint: 'Groq anahtarı (gsk_...)',
    ),
    AiProviderPreset(
      id: 'yandex',
      label: 'Yandex AI Studio',
      kind: AiProviderKind.openAiCompatible,
      description: 'Klasör kimliği gerekir; deneme kotası',
      baseUrl: 'https://llm.api.cloud.yandex.net/v1',
      defaultModel: 'yandexgpt-lite',
      suggestedModels: ['yandexgpt-lite', 'yandexgpt'],
      requiresFolderId: true,
      authHeader: 'api-key',
      keyHint: 'Yandex API anahtarı (AQVN...)',
    ),
  ];

  static AiProviderPreset getProvider(String id) {
    return providers.firstWhere(
      (provider) => provider.id == id,
      orElse: () => providers.first,
    );
  }

  // ── Sağlayıcı Seçimi ──
  static Future<String> getProviderId() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_providerPrefsKey);
    if (stored != null && providers.any((provider) => provider.id == stored)) {
      return stored;
    }
    return providers.first.id;
  }

  static Future<void> setProviderId(String providerId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_providerPrefsKey, providerId);
  }

  // ── Model Seçimi ──
  static Future<String> getModelId({String providerId = 'gemini'}) async {
    final prefs = await SharedPreferences.getInstance();
    final preset = getProvider(providerId);
    final stored = prefs.getString('ai_model_$providerId');
    if (stored != null && stored.trim().isNotEmpty) return stored.trim();
    if (providerId == 'gemini') {
      final legacy = prefs.getString(_geminiModelPrefsKey);
      if (legacy != null && geminiModels.any((model) => model.id == legacy)) {
        return legacy;
      }
      return defaultModelId;
    }
    return preset.defaultModel;
  }

  static Future<void> setModelId(
    String modelId, {
    String providerId = 'gemini',
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmed = modelId.trim();
    await prefs.setString('ai_model_$providerId', trimmed);
    if (providerId == 'gemini') {
      await prefs.setString(_geminiModelPrefsKey, trimmed);
    }
  }

  /// Yandex gibi klasör kimliği isteyen sağlayıcılar için.
  static Future<String?> getFolderId({String providerId = 'yandex'}) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('ai_folder_$providerId');
  }

  static Future<void> setFolderId(
    String folderId, {
    String providerId = 'yandex',
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('ai_folder_$providerId', folderId.trim());
  }

  /// Seçili Gemini modeli önce denenir; kota/erişim hatasında sırayla diğerleri.
  static Future<List<String>> _geminiModelCandidates() async {
    final selected = await getModelId();
    final candidates = <String>[
      selected,
      ...geminiModels.map((model) => model.id).where((id) => id != selected),
    ];
    return candidates;
  }

  /// Seçili model + sağlayıcının önerdiği diğer modeller.
  static Future<List<String>> _openAiModelCandidates(
    AiProviderPreset preset,
  ) async {
    final selected = await getModelId(providerId: preset.id);
    return <String>{
      selected,
      ...preset.suggestedModels,
      preset.defaultModel,
    }.where((model) => model.trim().isNotEmpty).toList();
  }

  // ── API Anahtarı Yönetimi ──
  static String _keyPrefFor(String providerId) =>
      providerId == 'gemini' ? _apiKeyPrefsKey : 'ai_api_key_$providerId';

  static Future<String?> getApiKey({String providerId = 'gemini'}) async {
    final keyName = _keyPrefFor(providerId);
    final secureValue = await _secureStorage.read(key: keyName);
    if (secureValue != null && secureValue.isNotEmpty) return secureValue;

    final prefs = await SharedPreferences.getInstance();
    final legacyValue = prefs.getString(keyName);
    if (legacyValue == null || legacyValue.isEmpty) return legacyValue;

    // Eski kurulumlardaki anahtarları güvenli depoya taşı; başarılı yazımdan
    // sonra düz metin kopyasını silerek geçişi kayıpsız tamamla.
    try {
      await _secureStorage.write(key: keyName, value: legacyValue);
      await prefs.remove(keyName);
    } catch (_) {
      // Güvenli depo geçici olarak kullanılamazsa eski anahtarı koru.
    }
    return legacyValue;
  }

  static Future<void> setApiKey(
    String key, {
    String providerId = 'gemini',
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final keyName = _keyPrefFor(providerId);
    await _secureStorage.write(key: keyName, value: key.trim());
    await prefs.remove(keyName);
  }

  static Future<void> removeApiKey({String providerId = 'gemini'}) async {
    final prefs = await SharedPreferences.getInstance();
    final keyName = _keyPrefFor(providerId);
    await _secureStorage.delete(key: keyName);
    await prefs.remove(keyName);
  }

  // ── Analiz ayarları ──
  static Future<int> getKeywordCount() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keywordCountPrefsKey) ?? 15;
  }

  static Future<void> setKeywordCount(int count) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keywordCountPrefsKey, count);
  }

  // ── Çevrimdışı Sözlük / Model Güncelleme Altyapısı ──
  static Future<bool> updateOfflineModel() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      const defaultVocabulary = {
        'version': '2.0.0',
        'updatedAt': '2026-11-15',
        'categories': [
          'insan',
          'çocuk',
          'kadın',
          'erkek',
          'bebek',
          'genç',
          'yaşlı',
          'kıyafet',
          'mavi kazak',
          'kırmızı elbise',
          'gömlek',
          'ceket',
          'kot',
          'ayakkabı',
          'şapka',
          'gözlük',
          'pantolon',
          'tişört',
          'taşıt',
          'araba',
          'kırmızı araba',
          'mavi araba',
          'beyaz araba',
          'siyah araba',
          'bisiklet',
          'motosiklet',
          'otobüs',
          'uçak',
          'tren',
          'doğa',
          'deniz',
          'sahil',
          'orman',
          'ağaç',
          'dağ',
          'güneş',
          'gün batımı',
          'kar',
          'yağmur',
          'çiçek',
          'gökyüzü',
          'bulut',
          'yemek',
          'karpuz',
          'elma',
          'kahve',
          'çay',
          'pasta',
          'ekmek',
          'meyve',
          'kahvaltı',
          'akşam yemeği',
          'pizza',
          'et',
          'tatlı',
          'mekan',
          'ev',
          'ofis',
          'okul',
          'park',
          'bahçe',
          'salon',
          'mutfak',
          'restoran',
          'sokak',
          'hastane',
          'otel',
          'hayvan',
          'kedi',
          'köpek',
          'kuş',
          'at',
          'balık',
          'belge',
          'fatura',
          'makbuz',
          'sözleşme',
          'rapor',
          'kimlik',
          'pasaport',
          'not',
          'kitap',
          'kartvizit',
        ],
      };

      await prefs.setString(
        _offlineVocabPrefsKey,
        jsonEncode(defaultVocabulary),
      );
      return true;
    } catch (e) {
      debugPrint('Çevrimdışı model güncelleme hatası: $e');
      return false;
    }
  }

  static Future<List<String>> getOfflineVocabulary() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final content = prefs.getString(_offlineVocabPrefsKey);
      if (content != null && content.isNotEmpty) {
        final map = jsonDecode(content) as Map<String, dynamic>;
        final list = map['categories'] as List<dynamic>?;
        if (list != null) {
          return list.map((e) => e.toString()).toList();
        }
      }
    } catch (_) {}
    return const [
      'çocuk',
      'mavi kazak',
      'karpuz',
      'bisiklet',
      'araba',
      'belge',
      'fatura',
      'toplantı',
      'kedi',
      'köpek',
      'çiçek',
      'deniz',
      'kahve',
      'yemek',
      'aile',
      'tatil',
    ];
  }

  // ──────────────────────────────────────────────────────────────────────────
  // MULTIMODAL AI ANALİZİ
  // ──────────────────────────────────────────────────────────────────────────
  static Future<AiAnalysisResult> analyzeNote(Note note) async {
    final providerId = await getProviderId();
    final preset = getProvider(providerId);
    final apiKey = await getApiKey(providerId: providerId);
    final hasKey = apiKey != null && apiKey.isNotEmpty;

    debugPrint(
      '🔑 AI anahtarı (${preset.label}): '
      '${hasKey ? 'VAR ✅' : 'YOK ❌ (çevrimdışı moda geçiliyor)'}',
    );

    if (hasKey) {
      try {
        final result = preset.kind == AiProviderKind.gemini
            ? await _analyzeWithGemini(note, apiKey)
            : await _analyzeWithOpenAiCompatible(note, preset, apiKey);

        _updateStatus(
          AiStatusSnapshot(
            status: AiStatus.ready,
            message: result.engineModel == null
                ? preset.label
                : '${preset.label} • ${result.engineModel}',
            providerId: providerId,
            modelId: result.engineModel ?? '',
          ),
        );
        return result;
      } on AiApiException catch (e) {
        if (e.isQuotaError) {
          debugPrint(
            '⚠️ ${preset.label} kotası doldu (HTTP 429). '
            'ai.dev/rate-limit adresinden kotayı kontrol edin veya '
            'Ayarlar > AI bölümünden başka bir sağlayıcı/model seçin.',
          );
        }
        debugPrint('AI analizinde hata oluştu, çevrimdışı moda geçiliyor: $e');
        _updateStatus(
          AiStatusSnapshot(
            status: e.isQuotaError ? AiStatus.quota : AiStatus.offline,
            message: e.isQuotaError
                ? 'Kota doldu (HTTP 429)'
                : 'Bağlantı hatası: HTTP ${e.statusCode}',
            providerId: providerId,
            modelId: e.model,
          ),
        );
      } catch (e) {
        debugPrint('AI analizinde hata oluştu, çevrimdışı moda geçiliyor: $e');
        _updateStatus(
          AiStatusSnapshot(
            status: AiStatus.offline,
            message: 'Bağlantı hatası',
            providerId: providerId,
          ),
        );
      }
    } else {
      _updateStatus(
        AiStatusSnapshot(
          status: AiStatus.offline,
          message: 'API anahtarı yok',
          providerId: providerId,
        ),
      );
    }

    return await _analyzeOffline(note);
  }

  /// 1. Çevrimiçi Gemini Flash Multimodal Analiz Motoru
  static Future<AiAnalysisResult> _analyzeWithGemini(
    Note note,
    String apiKey,
  ) async {
    final parts = <Map<String, dynamic>>[];

    final keywordCount = await getKeywordCount();
    final libraryInstructions = await AiPromptLibrary.instructionsFor(
      keywordCount: keywordCount,
      hasPhoto: note.hasImages,
      hasVideo: note.hasVideos,
      hasPdf: note.documents.any(
        (document) => document.extension.toLowerCase() == 'pdf',
      ),
      hasAudio: note.hasAudio,
      hasTextDocument: note.documents.any(
        (document) => const [
          'txt',
          'csv',
          'md',
          'json',
          'xml',
          'html',
          'log',
        ].contains(document.extension.toLowerCase()),
      ),
    );
    final noteText = [
      if (libraryInstructions.isNotEmpty) libraryInstructions,
      'Not Başlığı: "${note.title}"\nNot İçeriği: "${note.content}"',
    ].join('\n\n');
    parts.add({'text': noteText});

    var totalInlineBytes = 0;

    // 2. Fotoğrafları ekle
    for (int i = 0; i < note.imagesFilePaths.length && i < 3; i++) {
      totalInlineBytes += await _tryAddInlineMedia(
        parts: parts,
        path: note.imagesFilePaths[i],
        mimeType: 'image/jpeg',
        maxItemBytes: _maxInlineImageBytes,
        remainingBudget: _maxTotalInlineBytes - totalInlineBytes,
      );
    }

    // 3. Ses kayıtlarını ekle
    for (int i = 0; i < note.audios.length && i < 2; i++) {
      final audio = note.audios[i];
      if (audio.filePath.isNotEmpty) {
        final ext = audio.name.contains('.')
            ? audio.name.split('.').last.toLowerCase()
            : '';
        final mimeType = switch (ext) {
          'mp3' => 'audio/mp3',
          'ogg' => 'audio/ogg',
          'wav' => 'audio/wav',
          'flac' => 'audio/flac',
          'aac' => 'audio/aac',
          _ => 'audio/m4a',
        };
        totalInlineBytes += await _tryAddInlineMedia(
          parts: parts,
          path: audio.filePath,
          mimeType: mimeType,
          maxItemBytes: _maxInlineAudioBytes,
          remainingBudget: _maxTotalInlineBytes - totalInlineBytes,
        );
      }
    }

    // 4. Video içeriklerini ekle
    for (int i = 0; i < note.videos.length && i < 2; i++) {
      final video = note.videos[i];
      if (video.filePath.isNotEmpty) {
        final ext = video.name.contains('.')
            ? video.name.split('.').last.toLowerCase()
            : '';
        final mimeType = switch (ext) {
          'mov' => 'video/quicktime',
          'avi' => 'video/x-msvideo',
          'mkv' => 'video/x-matroska',
          'webm' => 'video/webm',
          _ => 'video/mp4',
        };
        final addedBytes = await _tryAddInlineMedia(
          parts: parts,
          path: video.filePath,
          mimeType: mimeType,
          maxItemBytes: _maxInlineVideoBytes,
          remainingBudget: _maxTotalInlineBytes - totalInlineBytes,
        );
        totalInlineBytes += addedBytes;
        if (addedBytes == 0 && video.thumbnailFilePath.isNotEmpty) {
          totalInlineBytes += await _tryAddInlineMedia(
            parts: parts,
            path: video.thumbnailFilePath,
            mimeType: 'image/jpeg',
            maxItemBytes: _maxInlineImageBytes,
            remainingBudget: _maxTotalInlineBytes - totalInlineBytes,
          );
        }
      }
    }

    // 5. Belgeleri ekle
    for (int i = 0; i < note.documents.length && i < 3; i++) {
      final doc = note.documents[i];
      if (doc.filePath.isEmpty) continue;

      final ext = doc.extension.toLowerCase();

      if (ext == 'pdf') {
        final added = await _tryAddInlineMedia(
          parts: parts,
          path: doc.filePath,
          mimeType: 'application/pdf',
          maxItemBytes: _maxInlineDocumentBytes,
          remainingBudget: _maxTotalInlineBytes - totalInlineBytes,
        );
        if (added > 0) {
          debugPrint('✅ PDF başarıyla eklendi: ${doc.name} ($added bayt)');
          totalInlineBytes += added;
        } else {
          debugPrint(
            '❌ PDF EKLENEMEDİ (Boyut çok büyük veya bütçe doldu): ${doc.name}',
          );
        }
      } else if ([
        'txt',
        'csv',
        'md',
        'json',
        'xml',
        'html',
        'log',
      ].contains(ext)) {
        try {
          final bytes = await NoteFileStorage.readBytes(doc.filePath);
          final text = utf8.decode(bytes, allowMalformed: true);
          final trimmedText = text.length > 10000
              ? '${text.substring(0, 10000)}... (kesildi)'
              : text;
          parts.add({'text': 'Belge: ${doc.name}\nİçerik:\n$trimmedText'});
          totalInlineBytes += bytes.length;
          debugPrint('✅ Metin belgesi eklendi: ${doc.name}');
        } catch (e) {
          debugPrint('Metin belgesi okunamadı: $e');
        }
      } else {
        parts.add({
          'text':
              'Belge: ${doc.name} (${ext.toUpperCase()} formatı - içerik okunamadı)',
        });
      }
    }

    // 6. Gemini API Çağrısı (model yedeği ile)
    final candidates = await _geminiModelCandidates();
    AiApiException? lastError;

    // 1. tur: Google Arama aracı ile. 2. tur: kota nedeniyle başarısızsa
    // arama aracı olmadan (arama kotası model kotasından ayrı işler).
    for (final useSearchTool in const [true, false]) {
      for (final modelId in candidates) {
        try {
          final result = await _requestGeminiModel(
            modelId: modelId,
            parts: parts,
            apiKey: apiKey,
            note: note,
            useSearchTool: useSearchTool,
          );
          // Yedek model çalıştıysa sonraki notlarda tekrar tekrar
          // başarısız modeli denememek için onu seçili model yap.
          if (modelId != await getModelId()) {
            await setModelId(modelId);
            debugPrint('💾 Çalışan model kaydedildi: $modelId');
          }
          return result;
        } on AiApiException catch (error) {
          lastError = error;
          debugPrint(
            '⚠️ Model "$modelId"${useSearchTool ? ' (arama açık)' : ''} '
            'başarısız (HTTP ${error.statusCode}). '
            '${error.canRetryWithAnotherModel ? 'Sıradaki model denenecek.' : 'Yeniden denemek anlamsız.'}',
          );
          if (!error.canRetryWithAnotherModel) rethrow;
        }
      }
      if (lastError?.isQuotaError != true) break;
    }

    throw lastError ??
        AiApiException(
          statusCode: 0,
          message: 'Hiçbir Gemini modeli yanıt vermedi.',
          provider: 'gemini',
        );
  }

  /// Tek bir model için `generateContent` isteği atar.
  static Future<AiAnalysisResult> _requestGeminiModel({
    required String modelId,
    required List<Map<String, dynamic>> parts,
    required String apiKey,
    required Note note,
    bool useSearchTool = true,
  }) async {
    final url = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/$modelId:generateContent',
    );

    final response = await http
        .post(
          url,
          headers: {
            'Content-Type': 'application/json',
            'x-goog-api-key': apiKey,
          },
          body: jsonEncode({
            'contents': [
              {'parts': parts},
            ],
            if (useSearchTool)
              'tools': [
                {'google_search': {}},
              ],
            'generationConfig': {'temperature': 0.2, 'maxOutputTokens': 4096},
          }),
        )
        .timeout(const Duration(seconds: 45));

    debugPrint('--- GEMINI API CEVABI ($modelId) ---');
    debugPrint('Status Code: ${response.statusCode}');
    debugPrint('Body: ${response.body}');
    debugPrint('--------------------------');

    if (response.statusCode == 200) {
      final json = jsonDecode(response.body);
      final candidate = json['candidates']?[0];
      final text = candidate?['content']?['parts']?[0]?['text'] as String?;
      final finishReason = candidate?['finishReason'] as String?;
      final thoughts =
          json['usageMetadata']?['thoughtsTokenCount'] as int? ?? 0;

      if (finishReason == 'MAX_TOKENS') {
        debugPrint(
          '⚠️ Yanıt token sınırına takıldı ($modelId). '
          'Düşünme tokenı: $thoughts. Çıktı kısalmış olabilir.',
        );
      }

      if (text != null && text.isNotEmpty) {
        return _parseAnalysisText(
          text: text,
          engine: 'gemini',
          modelId: modelId,
          noteTitle: note.title,
          note: note,
        );
      }
    }

    throw AiApiException(
      statusCode: response.statusCode,
      message: _extractApiErrorMessage(response.body),
      model: modelId,
      provider: 'gemini',
    );
  }

  /// Konsolda tarihi `gg.aa.yyyy ss:dd` biçiminde gösterir.
  static String _logDate(DateTime date) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(date.day)}.${two(date.month)}.${date.year} '
        '${two(date.hour)}:${two(date.minute)}';
  }

  /// Notun içinde hangi öğelerin bulunduğunu kısa metinle anlatır.
  static String _describeNoteItems(Note? note) {
    if (note == null) return 'bilinmiyor';
    final parts = <String>[];
    if (note.content.trim().isNotEmpty) parts.add('metin');
    if (note.imagesFilePaths.isNotEmpty) {
      parts.add('${note.imagesFilePaths.length} fotoğraf');
    }
    if (note.audios.isNotEmpty) parts.add('${note.audios.length} ses');
    if (note.videos.isNotEmpty) parts.add('${note.videos.length} video');
    if (note.documents.isNotEmpty) parts.add('${note.documents.length} belge');
    if (note.locations.isNotEmpty) parts.add('${note.locations.length} konum');
    return parts.isEmpty ? 'boş' : parts.join(', ');
  }

  /// İndekslenen tek bir öğeyi (not) ve ondan çıkan kelimeleri gruplu yazar.
  ///
  /// Önceden kelimeler tek bir düz liste hâlinde basılıyordu; hangi nottan
  /// geldiği anlaşılmıyordu. Artık her öğe için önce kimlik bilgisi, sonra
  /// alfabetik sıralı indeks kelimeleri yazılır.
  static void _logIndexedItem({
    required Note? note,
    required String noteTitle,
    required String engine,
    required String modelId,
    required String? summary,
    required List<String> keywords,
  }) {
    final title = (note?.title ?? noteTitle).trim();
    final sorted = keywords.toSet().toList()..sort();

    debugPrint('');
    debugPrint('🗂️  ÖĞE: "${title.isEmpty ? '(başlıksız)' : title}"');
    if (note != null) {
      debugPrint('   • Kimlik : ${note.id}');
      debugPrint('   • Tarih  : ${_logDate(note.createdAt)}');
    }
    debugPrint('   • İçerik : ${_describeNoteItems(note)}');
    debugPrint(
      '   • Motor  : ${engine.toUpperCase()}'
      '${modelId.isEmpty ? '' : ' • $modelId'}',
    );
    if (summary != null && summary.trim().isNotEmpty) {
      debugPrint('   • Özet   : ${summary.trim()}');
    }
    debugPrint('   • İndeks kelimeleri (${sorted.length}):');
    for (var i = 0; i < sorted.length; i++) {
      final number = (i + 1).toString().padLeft(2, '0');
      debugPrint('       $number. ${sorted[i]}');
    }
    debugPrint('   ───────────────────────────────────────');
  }

  /// Modelin serbest metin yanıtından özet ve etiketleri çıkarır.
  ///
  /// Tüm sağlayıcılar aynı `ÖZET:` / `ETİKETLER:` biçimini döndürdüğü için
  /// ayrıştırma tek yerde tutulur.
  static AiAnalysisResult _parseAnalysisText({
    required String text,
    required String engine,
    required String modelId,
    required String noteTitle,
    Note? note,
  }) {
    String? summary;
    final keywords = <String>[];

    final lines = text.split('\n');
    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.toUpperCase().startsWith('ÖZET:')) {
        summary = trimmed.substring(5).trim();
      } else if (trimmed.toUpperCase().startsWith('ETİKETLER:')) {
        final rawTags = trimmed.substring(10).trim();
        final tagList = rawTags
            .split(',')
            .map((t) => t.trim().toLowerCase())
            .where((t) => t.isNotEmpty);
        keywords.addAll(tagList);
      }
    }

    if (keywords.isEmpty) {
      // Etiket satırı gelmediyse (ör. çıktı yarıda kesildiyse) özetten
      // anlamlı kelimeler çıkar; bağlaç ve etiket sözcükleri atılır.
      summary ??= text.trim();
      keywords.addAll(
        text
            .toLowerCase()
            .replaceAll(RegExp(r'^(özet|etiketler)\s*:', multiLine: true), ' ')
            .replaceAll(RegExp(r'[^a-z0-9çğıöşü\s]'), ' ')
            .split(RegExp(r'\s+'))
            .where((w) => w.length > 2 && !_stopWords.contains(w)),
      );
    }

    _logIndexedItem(
      note: note,
      noteTitle: noteTitle,
      engine: engine,
      modelId: modelId,
      summary: summary,
      keywords: keywords.toSet().toList(),
    );

    return AiAnalysisResult(
      visualSummary: summary,
      keywords: keywords.toSet().toList(),
      engine: engine,
      engineModel: modelId,
    );
  }

  /// API hata gövdesinden okunabilir mesaj çıkarır.
  static String _extractApiErrorMessage(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final error = decoded['error'];
        if (error is Map<String, dynamic>) {
          final message = error['message'];
          if (message is String && message.isNotEmpty) return message;
        }
        final message = decoded['message'];
        if (message is String && message.isNotEmpty) return message;
      }
    } catch (_) {
      // Gövde JSON değilse ham metni kısaltarak döndür.
    }
    return body.length > 200 ? '${body.substring(0, 200)}…' : body;
  }

  /// Ayarlar ekranındaki "Bağlantıyı test et" işlemi.
  ///
  /// Küçük bir istek atar ve sonucu Türkçe bir mesajla döndürür.
  /// Başarılı olursa çalışan modelin kimliği de döner.
  static Future<({bool ok, String message, String? modelId})> testConnection({
    String? providerId,
  }) async {
    final pid = providerId ?? await getProviderId();
    final preset = getProvider(pid);
    final apiKey = await getApiKey(providerId: pid);

    if (apiKey == null || apiKey.isEmpty) {
      final result = (
        ok: false,
        message: '❗ Önce ${preset.label} için bir API anahtarı kaydedin.',
        modelId: null,
      );
      _applyTestStatus(pid, result);
      return result;
    }

    final result = preset.kind == AiProviderKind.gemini
        ? await _testGemini(apiKey)
        : await _testOpenAiCompatible(preset, apiKey);
    _applyTestStatus(pid, result);
    return result;
  }

  static void _applyTestStatus(
    String providerId,
    ({bool ok, String message, String? modelId}) result,
  ) {
    final isQuota =
        result.message.contains('429') ||
        result.message.toLowerCase().contains('kota');
    _updateStatus(
      AiStatusSnapshot(
        status: result.ok
            ? AiStatus.ready
            : (isQuota ? AiStatus.quota : AiStatus.offline),
        message: result.message,
        providerId: providerId,
        modelId: result.modelId ?? '',
      ),
    );
  }

  static Future<({bool ok, String message, String? modelId})> _testGemini(
    String apiKey,
  ) async {
    final candidates = await _geminiModelCandidates();
    AiApiException? lastError;

    for (final modelId in candidates) {
      try {
        final url = Uri.parse(
          'https://generativelanguage.googleapis.com/v1beta/models/$modelId:generateContent',
        );
        final response = await http
            .post(
              url,
              headers: {
                'Content-Type': 'application/json',
                'x-goog-api-key': apiKey,
              },
              body: jsonEncode({
                'contents': [
                  {
                    'parts': [
                      {'text': 'Merhaba, kısaca "hazırım" yaz.'},
                    ],
                  },
                ],
                'generationConfig': {'maxOutputTokens': 256},
              }),
            )
            .timeout(const Duration(seconds: 20));

        debugPrint('🧪 Gemini testi ($modelId): HTTP ${response.statusCode}');
        if (response.statusCode == 200) {
          return (
            ok: true,
            message: '✅ Bağlantı başarılı: $modelId',
            modelId: modelId,
          );
        }

        final error = AiApiException(
          statusCode: response.statusCode,
          message: _extractApiErrorMessage(response.body),
          model: modelId,
          provider: 'gemini',
        );
        lastError = error;
        if (!error.canRetryWithAnotherModel) break;
      } catch (error) {
        return (ok: false, message: '❌ Bağlantı hatası: $error', modelId: null);
      }
    }

    return _testFailureResult(lastError);
  }

  static Future<({bool ok, String message, String? modelId})>
  _testOpenAiCompatible(AiProviderPreset preset, String apiKey) async {
    final candidates = await _openAiModelCandidates(preset);
    AiApiException? lastError;

    for (final modelId in candidates) {
      try {
        final content = <Map<String, dynamic>>[
          {'type': 'text', 'text': 'Merhaba, kısaca "hazırım" yaz.'},
        ];
        await _requestOpenAiModel(
          preset: preset,
          modelId: modelId,
          content: content,
          apiKey: apiKey,
          maxTokens: 64,
        );
        return (
          ok: true,
          message: '✅ Bağlantı başarılı: ${preset.label} • $modelId',
          modelId: modelId,
        );
      } on AiApiException catch (error) {
        lastError = error;
        debugPrint(
          '🧪 ${preset.label} testi ($modelId): HTTP ${error.statusCode}',
        );
        if (!error.canRetryWithAnotherModel) break;
      } catch (error) {
        return (ok: false, message: '❌ Bağlantı hatası: $error', modelId: null);
      }
    }

    return _testFailureResult(lastError);
  }

  static ({bool ok, String message, String? modelId}) _testFailureResult(
    AiApiException? detail,
  ) {
    if (detail == null) {
      return (
        ok: false,
        message: '❌ Hiçbir model yanıt vermedi.',
        modelId: null,
      );
    }
    if (detail.isQuotaError) {
      return (
        ok: false,
        message:
            '⚠️ Ücretsiz kota doldu (HTTP 429). Anahtarınızın günlük/dakikalık '
            'kotalarını kontrol edin, yeni bir anahtar oluşturun veya farklı '
            'bir model seçin.',
        modelId: null,
      );
    }
    if (detail.statusCode == 401 || detail.statusCode == 403) {
      return (
        ok: false,
        message: '🔒 Anahtar reddedildi (HTTP ${detail.statusCode}).',
        modelId: null,
      );
    }
    return (
      ok: false,
      message: '❌ HTTP ${detail.statusCode}: ${detail.message}',
      modelId: null,
    );
  }

  // ── OpenAI uyumlu sağlayıcılar ──────────────────────────────────────────
  /// OpenRouter, DeepSeek, Qwen, Kimi, Groq ve Yandex için metin + görsel
  /// analizi. Ses/video/PDF içerikleri bu uç noktalarda okunamadığı için
  /// yalnızca adları prompt'a eklenir.
  static Future<AiAnalysisResult> _analyzeWithOpenAiCompatible(
    Note note,
    AiProviderPreset preset,
    String apiKey,
  ) async {
    final keywordCount = await getKeywordCount();
    final libraryInstructions = await AiPromptLibrary.instructionsFor(
      keywordCount: keywordCount,
      hasPhoto: note.hasImages,
      hasVideo: note.hasVideos,
      hasPdf: note.documents.any(
        (document) => document.extension.toLowerCase() == 'pdf',
      ),
      hasAudio: note.hasAudio,
      hasTextDocument: note.documents.any(
        (document) => const [
          'txt',
          'csv',
          'md',
          'json',
          'xml',
          'html',
          'log',
        ].contains(document.extension.toLowerCase()),
      ),
    );
    final textContent = <Map<String, dynamic>>[
      {
        'type': 'text',
        'text': [
          if (libraryInstructions.isNotEmpty) libraryInstructions,
          'Not Başlığı: "${note.title}"\nNot İçeriği: "${note.content}"',
        ].join('\n\n'),
      },
    ];

    final unreadable = <String>[
      if (note.hasAudio) '${note.audios.length} ses kaydı',
      if (note.hasVideos) '${note.videos.length} video',
      for (final doc in note.documents)
        if (doc.extension.toLowerCase() == 'pdf') 'PDF: ${doc.name}',
    ];
    if (unreadable.isNotEmpty) {
      textContent.add({
        'type': 'text',
        'text':
            'Notta ayrıca şu dosyalar var (içerikleri bu modelde doğrudan '
            'okunamıyor, yalnızca adları veriliyor): ${unreadable.join(', ')}',
      });
    }

    // Metin belgelerini doğrudan prompt'a ekle.
    for (var i = 0; i < note.documents.length && i < 3; i++) {
      final doc = note.documents[i];
      if (doc.filePath.isEmpty) continue;
      final ext = doc.extension.toLowerCase();
      if (!['txt', 'csv', 'md', 'json', 'xml', 'html', 'log'].contains(ext)) {
        continue;
      }
      try {
        final bytes = await NoteFileStorage.readBytes(doc.filePath);
        final text = utf8.decode(bytes, allowMalformed: true);
        final trimmedText = text.length > 10000
            ? '${text.substring(0, 10000)}... (kesildi)'
            : text;
        textContent.add({
          'type': 'text',
          'text': 'Belge: ${doc.name}\nİçerik:\n$trimmedText',
        });
      } catch (error) {
        debugPrint('Belge okunamadı (${doc.name}): $error');
      }
    }

    // Görselleri data URL olarak ekle.
    final contentWithImages = List<Map<String, dynamic>>.from(textContent);
    var imageCount = 0;
    for (var i = 0; i < note.imagesFilePaths.length && i < 3; i++) {
      try {
        final bytes = await NoteFileStorage.readBytes(note.imagesFilePaths[i]);
        if (bytes.isEmpty || bytes.length > _maxInlineImageBytes) continue;
        contentWithImages.add({
          'type': 'image_url',
          'image_url': {'url': 'data:image/jpeg;base64,${base64Encode(bytes)}'},
        });
        imageCount++;
      } catch (error) {
        debugPrint('Görsel eklenemedi: $error');
      }
    }

    final candidates = await _openAiModelCandidates(preset);
    AiApiException? lastError;

    for (final modelId in candidates) {
      try {
        final result = await _requestOpenAiModel(
          preset: preset,
          modelId: modelId,
          content: imageCount > 0 ? contentWithImages : textContent,
          apiKey: apiKey,
          noteTitle: note.title,
          note: note,
        );
        if (modelId != await getModelId(providerId: preset.id)) {
          await setModelId(modelId, providerId: preset.id);
          debugPrint('💾 Çalışan model kaydedildi: $modelId');
        }
        return result;
      } on AiApiException catch (error) {
        lastError = error;
        debugPrint(
          '⚠️ ${preset.label} / "$modelId" başarısız '
          '(HTTP ${error.statusCode}).',
        );

        // Görsel desteklemeyen model: aynı modeli metinle bir kez daha dene.
        if (imageCount > 0 && error.statusCode == 400) {
          try {
            final result = await _requestOpenAiModel(
              preset: preset,
              modelId: modelId,
              content: textContent,
              apiKey: apiKey,
              noteTitle: note.title,
              note: note,
            );
            debugPrint('ℹ️ $modelId görsel olmadan çalıştı.');
            return result;
          } on AiApiException catch (retryError) {
            lastError = retryError;
            if (!retryError.canRetryWithAnotherModel) rethrow;
            continue;
          }
        }

        if (!error.canRetryWithAnotherModel) rethrow;
      }
    }

    throw lastError ??
        AiApiException(
          statusCode: 0,
          message: 'Hiçbir model yanıt vermedi.',
          provider: preset.id,
        );
  }

  /// OpenAI uyumlu bir sağlayıcıya `chat/completions` isteği atar.
  static Future<AiAnalysisResult> _requestOpenAiModel({
    required AiProviderPreset preset,
    required String modelId,
    required List<Map<String, dynamic>> content,
    required String apiKey,
    int maxTokens = 2048,
    String noteTitle = '',
    Note? note,
  }) async {
    final folderId = preset.requiresFolderId
        ? await getFolderId(providerId: preset.id)
        : null;
    if (preset.requiresFolderId && (folderId == null || folderId.isEmpty)) {
      throw AiApiException(
        statusCode: 0,
        message: 'Bu sağlayıcı için klasör kimliği (folder ID) gerekli.',
        model: modelId,
        provider: preset.id,
      );
    }

    final effectiveModel =
        preset.requiresFolderId &&
            folderId != null &&
            !modelId.startsWith('gpt://')
        ? 'gpt://$folderId/${modelId.endsWith('/latest') ? modelId : '$modelId/latest'}'
        : modelId;

    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Authorization': preset.authHeader == 'api-key'
          ? 'Api-Key $apiKey'
          : 'Bearer $apiKey',
      // OpenRouter sıralaması için; diğer sağlayıcılar yok sayar.
      'HTTP-Referer': 'https://foto-notlar.app',
      'X-Title': 'foto_notlar',
    };

    final response = await http
        .post(
          Uri.parse('${preset.baseUrl}/chat/completions'),
          headers: headers,
          body: jsonEncode({
            'model': effectiveModel,
            'messages': [
              {'role': 'user', 'content': content},
            ],
            'temperature': 0.2,
            'max_tokens': maxTokens,
          }),
        )
        .timeout(const Duration(seconds: 60));

    debugPrint('--- ${preset.label.toUpperCase()} CEVABI ($modelId) ---');
    debugPrint('Status Code: ${response.statusCode}');
    debugPrint('Body: ${response.body}');
    debugPrint('--------------------------');

    if (response.statusCode == 200) {
      final json = jsonDecode(response.body);
      final message = json['choices']?[0]?['message'];
      final rawContent = message?['content'];
      String? text;
      if (rawContent is String) {
        text = rawContent.trim();
      } else if (rawContent is List) {
        text = rawContent
            .whereType<Map>()
            .map((part) => part['text'])
            .whereType<String>()
            .join('\n')
            .trim();
      }

      if (text != null && text.isNotEmpty) {
        return _parseAnalysisText(
          text: text,
          engine: preset.id,
          modelId: modelId,
          noteTitle: noteTitle,
          note: note,
        );
      }
    }

    throw AiApiException(
      statusCode: response.statusCode,
      message: _extractApiErrorMessage(response.body),
      model: modelId,
      provider: preset.id,
    );
  }

  static Future<int> _tryAddInlineMedia({
    required List<Map<String, dynamic>> parts,
    required String path,
    required String mimeType,
    required int maxItemBytes,
    required int remainingBudget,
  }) async {
    if (path.isEmpty || remainingBudget <= 0) return 0;
    try {
      final sizeBytes = await NoteFileStorage.fileSize(path);
      if (sizeBytes <= 0 ||
          sizeBytes > maxItemBytes ||
          sizeBytes > remainingBudget) {
        return 0;
      }
      final bytes = await NoteFileStorage.readBytes(path);
      if (bytes.isEmpty ||
          bytes.length > maxItemBytes ||
          bytes.length > remainingBudget) {
        return 0;
      }
      parts.add({
        'inline_data': {'mime_type': mimeType, 'data': base64Encode(bytes)},
      });
      return bytes.length;
    } catch (error) {
      debugPrint('AI medya okunamadı ($path): $error');
      return 0;
    }
  }

  /// 2. Çevrimdışı / Yerel Analiz Motoru
  static Future<AiAnalysisResult> _analyzeOffline(Note note) async {
    final vocab = await getOfflineVocabulary();
    final detectedKeywords = <String>{};

    final fullText =
        '${note.title} ${note.content} ${note.documents.map((d) => d.name).join(' ')} ${note.videos.map((v) => v.name).join(' ')}'
            .toLowerCase();

    for (final word in vocab) {
      if (fullText.contains(word.toLowerCase())) {
        detectedKeywords.add(word.toLowerCase());
      }
    }

    if (note.hasImages) {
      detectedKeywords.addAll(['fotoğraf', 'görsel', 'resim']);
    }
    if (note.hasVideos) {
      detectedKeywords.addAll(['video', 'kayıt', 'klip']);
    }
    if (note.hasAudio) {
      detectedKeywords.addAll(['ses', 'ses kaydı', 'konuşma', 'müzik']);
    }
    if (note.hasDocuments) {
      detectedKeywords.addAll([
        'belge',
        'dosya',
        ...note.documents.map((d) => d.extension.toLowerCase()),
      ]);
    }
    if (note.hasLocation) {
      detectedKeywords.addAll([
        'konum',
        'harita',
        for (final location in note.locations)
          if (location.placeName != null) location.placeName!.toLowerCase(),
      ]);
    }

    final summary = detectedKeywords.isNotEmpty
        ? 'İçerik: ${detectedKeywords.take(6).join(', ')}'
        : 'Yerel içerik analizi tamamlandı';

    _logIndexedItem(
      note: note,
      noteTitle: note.title,
      engine: 'offline',
      modelId: 'yerel sözlük',
      summary: summary,
      keywords: detectedKeywords.toList(),
    );

    return AiAnalysisResult(
      visualSummary: summary,
      keywords: detectedKeywords.toList(),
    );
  }

  // ──────────────────────────────────────────────────────────────────────────
  // TOPLU ANALİZ (ZORLA YENİDEN İNDEKSLEME)
  // ──────────────────────────────────────────────────────────────────────────
  static Future<({int online, int offline})> indexAllNotes({
    required List<Note> notes,
    required Function(int current, int total) onProgress,
  }) async {
    debugPrint('📚 İndeksleme başladı. Toplam not sayısı: ${notes.length}');

    if (notes.isEmpty) {
      debugPrint('⚠️ İndekslenecek not bulunamadı!');
      return (online: 0, offline: 0);
    }

    var online = 0;
    var offline = 0;
    final digest = <String>[];

    for (int i = 0; i < notes.length; i++) {
      final note = notes[i];

      // Zorla yeniden indeksleme için hasAiIndex kontrolü kaldırıldı
      debugPrint(
        '🔄 İşleniyor (${i + 1}/${notes.length}): '
        '"${note.title}" • ${_describeNoteItems(note)}',
      );
      final result = await analyzeNote(note);
      note.aiVisualSummary = result.visualSummary;
      note.aiAudioTranscript = result.audioTranscript;
      note.aiKeywords = result.keywords;
      note.aiEngine = result.engine;

      final isOnline = result.engine != 'offline';
      if (isOnline) {
        online++;
      } else {
        offline++;
      }

      digest.add(
        '   ${isOnline ? '🌐' : '📴'} "${note.title}" — '
        '${result.engine}'
        '${result.engineModel == null ? '' : ' • ${result.engineModel}'}'
        ' • ${result.keywords.length} kelime',
      );

      onProgress(i + 1, notes.length);
    }

    debugPrint('📋 İndeksleme özeti (öğe → motor → kelime sayısı):');
    for (final line in digest) {
      debugPrint(line);
    }
    debugPrint(
      '✅ İndeksleme tamamlandı. Çevrimiçi: $online, çevrimdışı: $offline',
    );
    return (online: online, offline: offline);
  }

  // ──────────────────────────────────────────────────────────────────────────
  // TEKİL NOT İNDEKSLEME
  // ──────────────────────────────────────────────────────────────────────────
  /// Tek bir notu analiz eder, sonucu hem nesneye hem diske yazar.
  ///
  /// Not kartındaki menüden ve düzenleyicideki AI bölümünden çağrılır.
  static Future<AiAnalysisResult> indexSingleNote(Note note) async {
    final result = await analyzeNote(note);

    note.aiVisualSummary = result.visualSummary;
    note.aiAudioTranscript = result.audioTranscript;
    note.aiKeywords = result.keywords;
    note.aiEngine = result.engine;

    await NoteStorage.updateNoteById(note.id, (storedNote) {
      storedNote.aiVisualSummary = result.visualSummary;
      storedNote.aiAudioTranscript = result.audioTranscript;
      storedNote.aiKeywords = result.keywords;
      storedNote.aiEngine = result.engine;
    });

    debugPrint('✅ Tekil indeksleme kaydedildi: ${note.title}');
    return result;
  }

  /// Sends a follow-up question using the currently selected AI provider.
  static Future<String> askAboutItemAnalysis({
    required String noteTitle,
    required AiItemAnalysis analysis,
    required List<AiAnalysisChatMessage> history,
    required String question,
  }) async {
    final providerId = await getProviderId();
    final preset = getProvider(providerId);
    final apiKey = await getApiKey(providerId: providerId);
    if (apiKey == null || apiKey.trim().isEmpty) {
      throw AiApiException(
        statusCode: 0,
        message: 'AI sağlayıcısı için API anahtarı ayarlanmamış.',
        provider: providerId,
      );
    }
    final modelId = await getModelId(providerId: providerId);
    final itemContext = [
      'Not başlığı: $noteTitle',
      'İncelenen öğe/grup: ${analysis.itemName}',
      if (analysis.members.isNotEmpty)
        'Öğe adları: ${analysis.members.map((member) => member.itemName).join(', ')}',
      'İlk AI incelemesi: ${analysis.summary}',
      if (analysis.keywords.isNotEmpty)
        'Anahtar kelimeler: ${analysis.keywords.join(', ')}',
      'Yalnızca bu bağlam ve konuşma geçmişi hakkında yanıt ver. Bilmediğin '
          'ayrıntıları uydurma; gerekirse açıkça belirt.',
    ].join('\n');

    final responseText = switch (preset.kind) {
      AiProviderKind.gemini => await _askGeminiFollowUp(
        modelId: modelId,
        apiKey: apiKey,
        context: itemContext,
        analysisSummary: analysis.summary,
        history: history,
        question: question,
      ),
      AiProviderKind.openAiCompatible => await _askOpenAiFollowUp(
        preset: preset,
        modelId: modelId,
        apiKey: apiKey,
        context: itemContext,
        history: history,
        question: question,
      ),
    };
    return responseText;
  }

  static Future<String> _askGeminiFollowUp({
    required String modelId,
    required String apiKey,
    required String context,
    required String analysisSummary,
    required List<AiAnalysisChatMessage> history,
    required String question,
  }) async {
    final contents = <Map<String, dynamic>>[
      {
        'role': 'user',
        'parts': [
          {
            'text':
                'Bu analizi temel alarak devam sorularını yanıtla.\n$context',
          },
        ],
      },
      {
        'role': 'model',
        'parts': [
          {'text': analysisSummary},
        ],
      },
      for (final message in history)
        {
          'role': message.role == 'assistant' ? 'model' : 'user',
          'parts': [
            {'text': message.text},
          ],
        },
      {
        'role': 'user',
        'parts': [
          {'text': question},
        ],
      },
    ];
    final response = await http
        .post(
          Uri.parse(
            'https://generativelanguage.googleapis.com/v1beta/models/$modelId:generateContent',
          ),
          headers: {
            'Content-Type': 'application/json',
            'x-goog-api-key': apiKey,
          },
          body: jsonEncode({
            'contents': contents,
            'generationConfig': {'temperature': 0.4, 'maxOutputTokens': 2048},
          }),
        )
        .timeout(const Duration(seconds: 60));
    if (response.statusCode == 200) {
      final json = jsonDecode(response.body);
      final parts = json['candidates']?[0]?['content']?['parts'];
      final text = parts is List
          ? parts
                .whereType<Map>()
                .map((part) => part['text'])
                .whereType<String>()
                .join('\n')
                .trim()
          : '';
      if (text.isNotEmpty) return text;
    }
    throw AiApiException(
      statusCode: response.statusCode,
      message: _extractApiErrorMessage(response.body),
      model: modelId,
      provider: 'gemini',
    );
  }

  static Future<String> _askOpenAiFollowUp({
    required AiProviderPreset preset,
    required String modelId,
    required String apiKey,
    required String context,
    required List<AiAnalysisChatMessage> history,
    required String question,
  }) async {
    final folderId = preset.requiresFolderId
        ? await getFolderId(providerId: preset.id)
        : null;
    if (preset.requiresFolderId && (folderId == null || folderId.isEmpty)) {
      throw AiApiException(
        statusCode: 0,
        message: 'Bu sağlayıcı için klasör kimliği (folder ID) gerekli.',
        model: modelId,
        provider: preset.id,
      );
    }
    final effectiveModel =
        preset.requiresFolderId &&
            folderId != null &&
            !modelId.startsWith('gpt://')
        ? 'gpt://$folderId/${modelId.endsWith('/latest') ? modelId : '$modelId/latest'}'
        : modelId;
    final response = await http
        .post(
          Uri.parse('${preset.baseUrl}/chat/completions'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': preset.authHeader == 'api-key'
                ? 'Api-Key $apiKey'
                : 'Bearer $apiKey',
            'HTTP-Referer': 'https://foto-notlar.app',
            'X-Title': 'foto_notlar',
          },
          body: jsonEncode({
            'model': effectiveModel,
            'messages': [
              {'role': 'system', 'content': context},
              for (final message in history)
                {
                  'role': message.role == 'assistant' ? 'assistant' : 'user',
                  'content': message.text,
                },
              {'role': 'user', 'content': question},
            ],
            'temperature': 0.4,
            'max_tokens': 2048,
          }),
        )
        .timeout(const Duration(seconds: 60));
    if (response.statusCode == 200) {
      final json = jsonDecode(response.body);
      final content = json['choices']?[0]?['message']?['content'];
      final text = content is String
          ? content.trim()
          : content is List
          ? content
                .whereType<Map>()
                .map((part) => part['text'])
                .whereType<String>()
                .join('\n')
                .trim()
          : '';
      if (text.isNotEmpty) return text;
    }
    throw AiApiException(
      statusCode: response.statusCode,
      message: _extractApiErrorMessage(response.body),
      model: modelId,
      provider: preset.id,
    );
  }

  static Future<AiItemAnalysis> reanalyzeItemAnalysis(
    Note note,
    AiItemAnalysis previous,
  ) async {
    final updated = previous.itemType == 'group'
        ? await indexSelectedItems(
            note,
            items: previous.members,
            analysisId: previous.itemId,
          )
        : await indexSingleItem(
            note,
            itemType: previous.itemType,
            itemId: previous.itemId,
            itemName: previous.itemName,
          );
    final preserved = updated.copyWith(chatMessages: previous.chatMessages);
    final key = aiItemAnalysisKey(preserved.itemType, preserved.itemId);
    note.aiItemAnalyses[key] = preserved;
    await NoteStorage.updateNoteById(note.id, (storedNote) {
      storedNote.aiItemAnalyses[key] = preserved;
    });
    return preserved;
  }

  /// Tek bir eki analiz eder; diğer ekler bu isteğe dahil edilmez.
  static Future<AiItemAnalysis> indexSingleItem(
    Note note, {
    required String itemType,
    required String itemId,
    required String itemName,
  }) async {
    final selected = Note(
      id: note.id,
      title: note.title,
      content: '',
      createdAt: note.createdAt,
      updatedAt: note.updatedAt,
      imagesFilePaths: itemType == 'image' ? [itemId] : const [],
      audios: itemType == 'audio'
          ? note.audios.where((item) => item.id == itemId).toList()
          : const [],
      documents: itemType == 'document'
          ? note.documents.where((item) => item.id == itemId).toList()
          : const [],
      videos: itemType == 'video'
          ? note.videos.where((item) => item.id == itemId).toList()
          : const [],
    );
    final itemExists = switch (itemType) {
      'image' => note.imagesFilePaths.contains(itemId),
      'audio' => note.audios.any((item) => item.id == itemId),
      'document' => note.documents.any((item) => item.id == itemId),
      'video' => note.videos.any((item) => item.id == itemId),
      _ => false,
    };
    if (!itemExists) throw StateError('Bu ek artık notta bulunmuyor.');

    final result = await analyzeNote(selected);
    String? previewPath;
    if (itemType == 'image') previewPath = itemId;
    if (itemType == 'video') {
      for (final video in note.videos) {
        if (video.id == itemId && video.thumbnailFilePath.isNotEmpty) {
          previewPath = video.thumbnailFilePath;
          break;
        }
      }
    }

    final analysis = AiItemAnalysis(
      itemType: itemType,
      itemId: itemId,
      itemName: itemName,
      summary: result.visualSummary ?? 'Analiz tamamlandı.',
      keywords: result.keywords,
      engine: result.engine,
      engineModel: result.engineModel,
      previewPath: previewPath,
      analyzedAt: DateTime.now(),
    );
    final key = aiItemAnalysisKey(itemType, itemId);
    note.aiItemAnalyses[key] = analysis;
    await NoteStorage.updateNoteById(note.id, (storedNote) {
      storedNote.aiItemAnalyses[key] = analysis;
    });
    return analysis;
  }

  /// Birden fazla seçili eki birlikte analiz eder; not metni analiz isteğine eklenmez.
  static Future<AiItemAnalysis> indexSelectedItems(
    Note note, {
    required List<AiItemReference> items,
    String? analysisId,
  }) async {
    if (items.length < 2) {
      throw ArgumentError('Birlikte analiz için en az iki ek seçin.');
    }
    final itemIds = items
        .map((item) => '${item.itemType}:${item.itemId}')
        .toSet();
    final expectedIds = <String>{
      ...note.imagesFilePaths.map((id) => 'image:$id'),
      ...note.audios.map((item) => 'audio:${item.id}'),
      ...note.documents.map((item) => 'document:${item.id}'),
      ...note.videos.map((item) => 'video:${item.id}'),
    };
    if (itemIds.length != items.length ||
        !itemIds.every(expectedIds.contains)) {
      throw StateError('Seçilen eklerden biri notta artık bulunmuyor.');
    }

    final selectedNote = Note(
      id: note.id,
      title: note.title,
      content: '',
      createdAt: note.createdAt,
      updatedAt: note.updatedAt,
      imagesFilePaths: items
          .where((item) => item.itemType == 'image')
          .map((item) => item.itemId)
          .toList(),
      audios: note.audios
          .where((item) => itemIds.contains('audio:${item.id}'))
          .map((item) => item.copyWith())
          .toList(),
      documents: note.documents
          .where((item) => itemIds.contains('document:${item.id}'))
          .map((item) => item.copyWith())
          .toList(),
      videos: note.videos
          .where((item) => itemIds.contains('video:${item.id}'))
          .map((item) => item.copyWith())
          .toList(),
    );
    final result = await analyzeNote(selectedNote);
    final groupId =
        analysisId ?? DateTime.now().microsecondsSinceEpoch.toString();
    final analysis = AiItemAnalysis(
      itemType: 'group',
      itemId: groupId,
      itemName: '${items.length} ek birlikte yorumlandı',
      summary: result.visualSummary ?? 'Analiz tamamlandı.',
      keywords: result.keywords,
      engine: result.engine,
      engineModel: result.engineModel,
      analyzedAt: DateTime.now(),
      members: List<AiItemReference>.unmodifiable(items),
    );
    final key = aiItemAnalysisKey('group', groupId);
    note.aiItemAnalyses[key] = analysis;
    await NoteStorage.updateNoteById(note.id, (storedNote) {
      storedNote.aiItemAnalyses[key] = analysis;
    });
    return analysis;
  }
}
