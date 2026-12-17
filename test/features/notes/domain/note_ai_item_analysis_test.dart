import 'package:flutter_test/flutter_test.dart';
import 'package:foto_notlar/features/notes/domain/entities/note.dart';

void main() {
  test('ek bazlı AI analizleri Note JSON round-trip içinde korunur', () {
    final analyzedAt = DateTime(2026, 12, 14, 11, 30);
    final note = Note(
      id: 'note-1',
      title: 'Seyahat notu',
      content: '',
      createdAt: DateTime(2026, 12, 14),
      updatedAt: DateTime(2026, 12, 14),
      imagesFilePaths: ['/media/photo.jpg'],
      imageDisplayNames: {'/media/photo.jpg': 'Sahil fotoğrafı'},
      backgroundImageDisplaySettings: const {
        'opacity': 0.42,
        'fit': 'contain',
        'alignmentX': 0.5,
        'alignmentY': -0.25,
        'zoom': 1.7,
        'overlayMode': 'dark',
        'overlayOpacity': 0.3,
        'blur': 4.0,
        'blurredContainFill': true,
      },
      aiItemAnalyses: {
        aiItemAnalysisKey('group', 'group-1'): AiItemAnalysis(
          itemType: 'group',
          itemId: 'group-1',
          itemName: '3 ek birlikte yorumlandı',
          summary: 'Deniz kıyısında gün batımı.',
          keywords: const ['deniz', 'gün batımı'],
          engine: 'gemini',
          engineModel: 'gemini-flash',
          previewPath: '/media/photo-preview.jpg',
          analyzedAt: analyzedAt,
          members: const [
            AiItemReference(
              itemType: 'document',
              itemId: 'pdf-1',
              itemName: 'bilet.pdf',
            ),
            AiItemReference(
              itemType: 'image',
              itemId: '/media/photo.jpg',
              itemName: 'sahil.jpg',
            ),
            AiItemReference(
              itemType: 'image',
              itemId: '/media/photo-2.jpg',
              itemName: 'günbatımı.jpg',
            ),
          ],
          chatMessages: [
            AiAnalysisChatMessage(
              role: 'user',
              text: 'Bu görsel hangi mevsimi gösteriyor?',
              createdAt: analyzedAt,
            ),
            AiAnalysisChatMessage(
              role: 'assistant',
              text: 'Sahildeki gün batımına göre yaz mevsimi olabilir.',
              createdAt: analyzedAt.add(const Duration(seconds: 2)),
            ),
          ],
        ),
      },
    );

    final restored = Note.fromJson(note.toJson());
    final analysis =
        restored.aiItemAnalyses[aiItemAnalysisKey('group', 'group-1')];

    expect(analysis, isNotNull);
    expect(analysis!.itemType, 'group');
    expect(analysis.itemId, 'group-1');
    expect(analysis.itemName, '3 ek birlikte yorumlandı');
    expect(analysis.members.map((member) => member.itemName), [
      'bilet.pdf',
      'sahil.jpg',
      'günbatımı.jpg',
    ]);
    expect(analysis.summary, 'Deniz kıyısında gün batımı.');
    expect(analysis.keywords, ['deniz', 'gün batımı']);
    expect(analysis.engine, 'gemini');
    expect(analysis.engineModel, 'gemini-flash');
    expect(analysis.previewPath, '/media/photo-preview.jpg');
    expect(analysis.analyzedAt, analyzedAt);
    expect(analysis.chatMessages, hasLength(2));
    expect(analysis.chatMessages.first.role, 'user');
    expect(
      analysis.chatMessages.first.text,
      'Bu görsel hangi mevsimi gösteriyor?',
    );
    expect(analysis.chatMessages.last.role, 'assistant');
    expect(
      analysis.chatMessages.last.createdAt,
      analyzedAt.add(const Duration(seconds: 2)),
    );
    expect(restored.imageDisplayNames['/media/photo.jpg'], 'Sahil fotoğrafı');
    expect(restored.backgroundImageDisplaySettings, {
      'opacity': 0.42,
      'fit': 'contain',
      'alignmentX': 0.5,
      'alignmentY': -0.25,
      'zoom': 1.7,
      'overlayMode': 'dark',
      'overlayOpacity': 0.3,
      'blur': 4.0,
      'blurredContainFill': true,
    });
    expect(restored.hasAiIndex, isTrue);
    expect(restored.searchableAiText, contains('deniz'));
  });

  test('eski Note JSON verileri ek analizi alanı olmadan okunabilir', () {
    final note = Note.fromMap({
      'id': 'legacy-note',
      'title': 'Eski not',
      'createdAt': DateTime(2026).toIso8601String(),
      'updatedAt': DateTime(2026).toIso8601String(),
    });

    expect(note.aiItemAnalyses, isEmpty);
    expect(note.imageDisplayNames, isEmpty);
    expect(note.hasAiIndex, isFalse);
  });
}
