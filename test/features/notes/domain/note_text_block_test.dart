import 'package:flutter_test/flutter_test.dart';
import 'package:foto_notlar/features/notes/domain/entities/note.dart';

void main() {
  test('text blocks and their style survive note serialization', () {
    final note = Note(
      id: 'formatted-note',
      title: 'Planning',
      content: 'First paragraph',
      createdAt: DateTime(2026, 4, 15),
      updatedAt: DateTime(2026, 4, 16),
      textBlocks: [
        NoteTextBlock(
          id: 'block-1',
          title: 'Overview',
          content: '**Important**',
          titleColorValue: 0xFF123456,
          textColorValue: 0xFF654321,
          fontFamily: 'serif',
          titleFontSize: 22,
          fontSize: 18,
        ),
      ],
    );

    final restored = Note.fromJson(note.toJson());
    final block = restored.textBlocks.single;

    expect(block.id, 'block-1');
    expect(block.title, 'Overview');
    expect(block.content, '**Important**');
    expect(block.titleColorValue, 0xFF123456);
    expect(block.textColorValue, 0xFF654321);
    expect(block.fontFamily, 'serif');
    expect(block.titleFontSize, 22);
    expect(block.fontSize, 18);
  });

  test('legacy note content is promoted to its first text block', () {
    final restored = Note.fromMap({
      'id': 'legacy-note',
      'title': 'Old note',
      'content': 'Old content',
      'createdAt': DateTime(2025).toIso8601String(),
      'updatedAt': DateTime(2025).toIso8601String(),
    });

    expect(restored.textBlocks, hasLength(1));
    expect(restored.textBlocks.single.id, 'legacy-legacy-note');
    expect(restored.textBlocks.single.content, 'Old content');
  });
}
