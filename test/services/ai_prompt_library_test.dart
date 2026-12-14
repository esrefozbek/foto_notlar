import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:foto_notlar/services/ai_prompt_library.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('prompt kayıt edilir ve uygulama türüyle eşleşince yüklenir', () async {
    await AiPromptLibrary.save([
      const AiPromptTemplate(
        id: 'photo-1',
        name: 'Fotoğraf açıklama',
        content: 'Görseldeki nesneleri listele. Tam {keywordCount} etiket üret.',
        category: AiPromptCategory.photo,
      ),
      const AiPromptTemplate(
        id: 'pdf-1',
        name: 'PDF özet',
        content: 'Tarih ve tutarları çıkar.',
        category: AiPromptCategory.pdf,
      ),
    ]);

    final instructions = await AiPromptLibrary.instructionsFor(
      hasPhoto: true,
      hasVideo: false,
      hasPdf: false,
      hasAudio: false,
      hasTextDocument: false,
      keywordCount: 15,
    );

    expect(instructions, contains('Fotoğraf açıklama'));
    expect(instructions, contains('Görseldeki nesneleri listele.'));
    expect(instructions, contains('Tam 15 etiket üret.'));
    expect(instructions, isNot(contains('{keywordCount}')));
    expect(instructions, isNot(contains('PDF özet')));
  });

  test('devre dışı prompt uygulanmaz', () async {
    await AiPromptLibrary.save([
      const AiPromptTemplate(
        id: 'disabled',
        name: 'Kapalı',
        content: 'Bu talimat kullanılmamalı.',
        category: AiPromptCategory.all,
        enabled: false,
      ),
    ]);

    final instructions = await AiPromptLibrary.instructionsFor(
      hasPhoto: false,
      hasVideo: false,
      hasPdf: false,
      hasAudio: false,
      hasTextDocument: false,
      keywordCount: 15,
    );

    expect(instructions, isNot(contains('Bu talimat kullanılmamalı.')));
    expect(instructions, contains('tam olarak 15 Türkçe etiket üret'));
  });

  test('ilk açılışta varsayılan promptu ekler ve sayıyı yerleştirir', () async {
    final prompts = await AiPromptLibrary.load();
    expect(prompts, hasLength(1));
    expect(prompts.single.id, AiPromptLibrary.defaultPromptId);
    expect(prompts.single.enabled, isTrue);

    final instructions = await AiPromptLibrary.instructionsFor(
      hasPhoto: false,
      hasVideo: false,
      hasPdf: false,
      hasAudio: false,
      hasTextDocument: false,
      keywordCount: 24,
    );
    expect(instructions, contains('24 adet Türkçe anahtar kelime'));
  });

  test(
    'önceki özel prompt kütüphaneye taşınır ve varsayılan devre dışı kalır',
    () async {
      SharedPreferences.setMockInitialValues({
        'custom_ai_prompt': 'Eski kullanıcının özel talimatı',
      });

      final prompts = await AiPromptLibrary.load();
      expect(prompts, hasLength(2));
      expect(prompts.first.id, AiPromptLibrary.defaultPromptId);
      expect(prompts.first.enabled, isFalse);
      expect(prompts.last.content, 'Eski kullanıcının özel talimatı');
      expect(prompts.last.enabled, isTrue);
      expect(
        (await SharedPreferences.getInstance()).containsKey('custom_ai_prompt'),
        isFalse,
      );
    },
  );

  test('genel prompt tür promptlarından önce gelir', () async {
    await AiPromptLibrary.save([
      const AiPromptTemplate(
        id: 'video',
        name: 'Video talimatı',
        content: 'Sahneleri sırala.',
        category: AiPromptCategory.video,
      ),
      const AiPromptTemplate(
        id: 'all',
        name: 'Genel talimat',
        content: 'Türkçe yanıtla.',
        category: AiPromptCategory.all,
      ),
    ]);

    final instructions = await AiPromptLibrary.instructionsFor(
      hasPhoto: false,
      hasVideo: true,
      hasPdf: false,
      hasAudio: false,
      hasTextDocument: false,
      keywordCount: 15,
    );

    expect(
      instructions.indexOf('Genel talimat'),
      lessThan(instructions.indexOf('Video talimatı')),
    );
  });
}
