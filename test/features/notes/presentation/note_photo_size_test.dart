import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:foto_notlar/features/notes/domain/entities/note.dart';
import 'package:foto_notlar/features/notes/presentation/screens/note_edit_screen.dart';
import 'package:foto_notlar/features/notes/presentation/widgets/photo_size_sheet.dart';

/// Fotoğraf/video görünümü menüsü, düzenleyicinin alt araç çubuğundaki
/// "Biçimlendirme ve görünüm" düğmesinden açılan alt sayfada yer alır.
Future<void> _openPhotoSizeMenu(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Biçimlendirme ve görünüm'));
  await tester.pumpAndSettle();

  // Alt sayfa açıldı mı? İlk bölüm başlığı görünür olmalı.
  expect(find.text('Sayfa yazı tipi'), findsOneWidget);

  final photoSizeItem = find.text('Fotoğraf görünümü');
  // Seçenek listenin altında kaldığı için sayfa kaydırılarak görünür yapılır.
  final sheet = find.byType(ListView).last;
  for (
    var attempt = 0;
    attempt < 6 && photoSizeItem.evaluate().isEmpty;
    attempt++
  ) {
    await tester.drag(sheet, const Offset(0, -200));
    await tester.pumpAndSettle();
  }
  await tester.pumpAndSettle();
  await tester.tap(photoSizeItem);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('tr_TR');
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('photo size menu saves the entered size', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: NoteEditScreen(
          note: Note(
            id: 'photo-note',
            title: 'Photo note',
            content: '',
            createdAt: DateTime(2026),
            updatedAt: DateTime(2026),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await _openPhotoSizeMenu(tester);
    final allScope = find.text('Tüm notlar');
    await tester.ensureVisible(allScope);
    await tester.pumpAndSettle();
    await tester.tap(allScope);
    await tester.pumpAndSettle();
    final exactToggle = find.byTooltip('Tam değer gir');
    await tester.ensureVisible(exactToggle);
    await tester.pumpAndSettle();
    await tester.tap(exactToggle);
    await tester.pumpAndSettle();

    final fields = find.descendant(
      of: find.byType(PhotoSizeSheet),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.first, '72');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Uygula'));
    await tester.pumpAndSettle();

    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString('note_editor_photo_size'), '72x72');
  });

  testWidgets('custom photo dimensions are validated and saved', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: NoteEditScreen(
          note: Note(
            id: 'custom-photo-note',
            title: 'Photo note',
            content: '',
            createdAt: DateTime(2026),
            updatedAt: DateTime(2026),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await _openPhotoSizeMenu(tester);
    final allScope = find.text('Tüm notlar');
    await tester.ensureVisible(allScope);
    await tester.pumpAndSettle();
    await tester.tap(allScope);
    await tester.pumpAndSettle();
    // Kare kilit açıkken tek alan vardır; ayrı genişlik/yükseklik için
    // kilidi kapat.
    final squareSwitch = find.text('Kare (1:1)');
    await tester.ensureVisible(squareSwitch);
    await tester.pumpAndSettle();
    await tester.tap(squareSwitch);
    await tester.pumpAndSettle();
    final exactToggle = find.byTooltip('Tam değer gir');
    await tester.ensureVisible(exactToggle);
    await tester.pumpAndSettle();
    await tester.tap(exactToggle);
    await tester.pumpAndSettle();

    final fields = find.descendant(
      of: find.byType(PhotoSizeSheet),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.at(0), '60');
    await tester.enterText(fields.at(1), '120');
    await tester.pumpAndSettle();
    expect(find.textContaining('72–512 px arasında'), findsOneWidget);

    await tester.enterText(fields.at(0), '96');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Uygula'));
    await tester.pumpAndSettle();

    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString('note_editor_photo_size'), '96x120');
  });

  testWidgets('video target saves a separate card size', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: NoteEditScreen(
          note: Note(
            id: 'video-size-note',
            title: 'Video size note',
            content: '',
            createdAt: DateTime(2026),
            updatedAt: DateTime(2026),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await _openPhotoSizeMenu(tester);
    final allScope = find.text('Tüm notlar');
    await tester.ensureVisible(allScope);
    await tester.pumpAndSettle();
    await tester.tap(allScope);
    await tester.pumpAndSettle();

    final videoTarget = find.descendant(
      of: find.byType(PhotoSizeSheet),
      matching: find.text('Video'),
    );
    await tester.ensureVisible(videoTarget);
    await tester.pumpAndSettle();
    await tester.tap(videoTarget);
    await tester.pumpAndSettle();

    final exactToggle = find.byTooltip('Tam değer gir');
    await tester.ensureVisible(exactToggle);
    await tester.pumpAndSettle();
    await tester.tap(exactToggle);
    await tester.pumpAndSettle();

    final fields = find.descendant(
      of: find.byType(PhotoSizeSheet),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.first, '120');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Uygula'));
    await tester.pumpAndSettle();

    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString('note_editor_video_size'), '120x120');
    // Video hedefi fotoğraf ölçüsünü değiştirmemeli.
    expect(preferences.getString('note_editor_photo_size'), isNull);
  });

  testWidgets('text blocks render their Markdown preview', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: NoteEditScreen(
          note: Note(
            id: 'markdown-note',
            title: 'Markdown note',
            content: 'Important text',
            createdAt: DateTime(2026),
            updatedAt: DateTime(2026),
            textBlocks: [
              NoteTextBlock(
                id: 'markdown-block',
                title: 'Overview',
                content: '# Plan\n\n**Important text**',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Plan'), findsOneWidget);
    expect(find.text('Important text'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('text blocks can be reordered without moving media sections', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: NoteEditScreen(
          note: Note(
            id: 'reorder-note',
            title: 'Reorder note',
            content: '',
            createdAt: DateTime(2026),
            updatedAt: DateTime(2026),
            textBlocks: [
              NoteTextBlock(id: 'first', title: 'First section', content: ''),
              NoteTextBlock(id: 'second', title: 'Second section', content: ''),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final blockMenu = find.byTooltip('Bölüm işlemleri').first;
    await tester.ensureVisible(blockMenu);
    await tester.pumpAndSettle();
    await tester.tap(blockMenu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sırayı değiştir'));
    await tester.pumpAndSettle();

    final handles = find.byIcon(Icons.drag_indicator_rounded);
    await tester.ensureVisible(handles.first);
    await tester.pumpAndSettle();
    final start = tester.getCenter(handles.first);
    final target = tester.getCenter(handles.last);
    final gesture = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.moveTo(target);
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    final firstSection = find.text('First section');
    final secondSection = find.text('Second section');
    expect(firstSection, findsOneWidget);
    expect(secondSection, findsOneWidget);
    expect(
      tester.getTopLeft(secondSection).dy,
      lessThan(tester.getTopLeft(firstSection).dy),
    );
    expect(tester.takeException(), isNull);
  });
}
