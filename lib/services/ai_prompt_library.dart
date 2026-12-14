import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Prompt'un otomatik uygulanacağı içerik kategorisi.
enum AiPromptCategory { all, photo, video, pdf, audio, textDocument }

class AiPromptTemplate {
  const AiPromptTemplate({
    required this.id,
    required this.name,
    required this.content,
    required this.category,
    this.enabled = true,
  });

  final String id;
  final String name;
  final String content;
  final AiPromptCategory category;
  final bool enabled;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'content': content,
    'category': category.name,
    'enabled': enabled,
  };

  factory AiPromptTemplate.fromJson(Map<String, dynamic> json) {
    final categoryName = json['category'] as String?;
    return AiPromptTemplate(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'Adsız prompt',
      content: json['content'] as String? ?? '',
      category: AiPromptCategory.values.firstWhere(
        (value) => value.name == categoryName,
        orElse: () => AiPromptCategory.all,
      ),
      enabled: json['enabled'] as bool? ?? true,
    );
  }
}

/// Prompt kütüphanesinin yerel kalıcılığı ve medya türü eşleştirmesi.
class AiPromptLibrary {
  AiPromptLibrary._();

  static const _storageKey = 'ai_prompt_library_v1';
  static const _legacyPromptKey = 'custom_ai_prompt';
  static const defaultPromptId = 'builtin-default-analysis';
  static const keywordCountPlaceholder = '{keywordCount}';

  static const defaultPrompt = AiPromptTemplate(
    id: defaultPromptId,
    name: 'Genel not analizi',
    content: 'Sen kişisel asistan ve çoklu ortam not analizcisisin. Sana verilen görsel, ses, belge veya içerikleri analiz et.\n'
        'Görsellerdeki nesneleri, renkleri, kişileri, ortamı ve etkinlikleri belirle.\n'
        'PDF veya belgelerdeki yazıları, başlıkları, tarihleri, tutarları ve önemli bilgileri çıkar.\n'
        'Ses ve videolardaki konuşma ve önemli sesleri özetle.\n'
        'Tanımlanabilir marka, yer, kişi veya tarihi eser varsa ve arama aracı mevcutsa bilgiyi doğrula.\n'
        'Yalnızca şu biçimde yanıt ver:\n'
        'ÖZET: <1-2 cümlelik Türkçe içerik özeti>\n'
        'ETİKETLER: <virgülle ayrılmış {keywordCount} adet Türkçe anahtar kelime>',
    category: AiPromptCategory.all,
  );

  static Future<List<AiPromptTemplate>> load() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_storageKey);
    if (raw == null || raw.isEmpty) {
      final legacyPrompt = preferences.getString(_legacyPromptKey)?.trim();
      final seeded = [
        AiPromptTemplate(
          id: defaultPrompt.id,
          name: defaultPrompt.name,
          content: defaultPrompt.content,
          category: defaultPrompt.category,
          enabled: legacyPrompt == null || legacyPrompt.isEmpty,
        ),
        if (legacyPrompt != null && legacyPrompt.isNotEmpty)
          AiPromptTemplate(
            id: 'migrated-custom-prompt',
            name: 'Önceki özel prompt',
            content: legacyPrompt,
            category: AiPromptCategory.all,
          ),
      ];
      await save(seeded);
      if (legacyPrompt != null && legacyPrompt.isNotEmpty) {
        await preferences.remove(_legacyPromptKey);
      }
      return seeded;
    }
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      final prompts = decoded
          .whereType<Map<String, dynamic>>()
          .map(AiPromptTemplate.fromJson)
          .toList();
      final legacyPrompt = preferences.getString(_legacyPromptKey)?.trim();
      if (legacyPrompt == null || legacyPrompt.isEmpty) return prompts;
      if (prompts.any((prompt) => prompt.id == 'migrated-custom-prompt')) {
        await preferences.remove(_legacyPromptKey);
        return prompts;
      }

      final migrated = [
        for (final prompt in prompts)
          if (prompt.id == defaultPromptId)
            AiPromptTemplate(
              id: prompt.id,
              name: prompt.name,
              content: prompt.content,
              category: prompt.category,
              enabled: false,
            )
          else
            prompt,
        AiPromptTemplate(
          id: 'migrated-custom-prompt',
          name: 'Önceki özel prompt',
          content: legacyPrompt,
          category: AiPromptCategory.all,
        ),
      ];
      await save(migrated);
      await preferences.remove(_legacyPromptKey);
      return migrated;
    } on FormatException {
      return const [];
    } on TypeError {
      return const [];
    }
  }

  static Future<void> save(List<AiPromptTemplate> prompts) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      _storageKey,
      jsonEncode(prompts.map((prompt) => prompt.toJson()).toList()),
    );
  }

  /// Uygun ve etkin prompt'ları genel prompt'tan türe özgüye doğru döndürür.
  static Future<String> instructionsFor({
    required int keywordCount,
    required bool hasPhoto,
    required bool hasVideo,
    required bool hasPdf,
    required bool hasAudio,
    required bool hasTextDocument,
  }) async {
    final prompts = await load();
    final matching = prompts.where((prompt) {
      if (!prompt.enabled || prompt.content.trim().isEmpty) return false;
      return switch (prompt.category) {
        AiPromptCategory.all => true,
        AiPromptCategory.photo => hasPhoto,
        AiPromptCategory.video => hasVideo,
        AiPromptCategory.pdf => hasPdf,
        AiPromptCategory.audio => hasAudio,
        AiPromptCategory.textDocument => hasTextDocument,
      };
    }).toList();
    matching.sort((a, b) {
      if (a.category != b.category) {
        if (a.category == AiPromptCategory.all) return -1;
        if (b.category == AiPromptCategory.all) return 1;
      }
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

    return matching
        .map(
          (prompt) => 'Prompt — ${prompt.name}:\n'
              '${prompt.content.trim().replaceAll(keywordCountPlaceholder, '$keywordCount')}',
        )
        .followedBy([
          'Etiket sayısı zorunluluğu: `ETİKETLER:` satırında tam olarak '
              '$keywordCount Türkçe etiket üret; daha az veya fazla üretme.',
        ])
        .join('\n\n');
  }
}
