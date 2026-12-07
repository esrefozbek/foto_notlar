import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'package:foto_notlar/models/note.dart';
import 'package:foto_notlar/widgets/media_transfer_dialog.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('tr_TR');
  });

  testWidgets('selects and returns multiple destination notes', (tester) async {
    final notes = [
      _note('first', 'First note'),
      _note('second', 'Second note'),
    ];
    MediaTransferResult? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showDialog<MediaTransferResult>(
                  context: context,
                  builder: (_) => MediaTransferDialog(
                    currentNoteId: 'source',
                    mediaType: 'Seçili öğeleri',
                    mediaName: '2 öğe',
                    loadNotes: () async => notes,
                  ),
                );
              },
              child: const Text('Open transfer'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open transfer'));
    await tester.pumpAndSettle();

    expect(find.byType(Checkbox), findsNWidgets(2));
    await tester.tap(find.byType(Checkbox).at(1));
    await tester.pumpAndSettle();
    expect(find.text('2 not seçildi'), findsOneWidget);

    await tester.tap(find.text('Kopyala (2 not)'));
    await tester.pumpAndSettle();

    expect(result?.targetNoteIds, {'first', 'second'});
    expect(result?.isMove, isFalse);
  });
}

Note _note(String id, String title) => Note(
  id: id,
  title: title,
  content: '',
  createdAt: DateTime(2026, 12, 7),
  updatedAt: DateTime(2026, 12, 7),
);
