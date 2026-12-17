import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:foto_notlar/features/notes/domain/entities/note.dart';
import 'package:foto_notlar/features/notes/presentation/screens/note_edit_screen.dart';
import 'package:foto_notlar/features/notes/presentation/widgets/photo_size_sheet.dart';
import 'package:foto_notlar/services/media_list_appearance_controller.dart';
import 'package:foto_notlar/services/media_list_card_shadow_controller.dart';
import 'package:foto_notlar/services/photo_shadow_controller.dart';
import 'package:foto_notlar/widgets/bottom_bar_shadow_studio.dart';
import 'package:foto_notlar/widgets/media_card_geometry.dart';

/// Fotoğraf/video görünüm menüsü, düzenleyicinin alt araç çubuğundaki
/// "Biçimlendirme ve görünüm" düğmesinden açılan araçlar sayfasındaki
/// "Fotoğraf görünümü" öğesiyle açılan [PhotoSizeSheet]'tir.
Future<void> _openPhotoSizeMenu(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Biçimlendirme ve görünüm'));
  await tester.pumpAndSettle();

  // Menü listesi tembel çizilir; "Fotoğraf görünümü" en altta olduğu için
  // önce listeyi kaydırıp öğeyi görünür hale getir.
  final menuItem = find.text('Fotoğraf görünümü');
  await tester.dragUntilVisible(
    menuItem,
    find.byType(ListView).last,
    const Offset(0, -240),
  );
  await tester.pumpAndSettle();
  await tester.tap(menuItem);
  await tester.pumpAndSettle();

  // Sayfa açıldı mı? Başlık ve ilk bölüm görünür olmalı.
  expect(find.text('Fotoğraf görünümü'), findsOneWidget);
  expect(find.text('Ölçüyü elle ayarla'), findsOneWidget);
  expect(find.text('Liste kartı'), findsOneWidget);
  // Liste dikdörtgeni ile fotoğraf/video kartı ayrı yönetilir.
  expect(find.text('Küçük görsel boyutu'), findsOneWidget);
  expect(find.text('Küçük görsel köşesi'), findsOneWidget);
  expect(find.text('Kart köşesi'), findsOneWidget);
  expect(find.text('Liste kartı köşesi'), findsOneWidget);
  expect(find.text('Kart gölgesi'), findsOneWidget);
  expect(find.text('Liste kartı gölgesi'), findsOneWidget);
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('tr_TR');
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('photo layout round-trips and old notes default to strip', () {
    final note = Note(
      id: 'layout-note',
      title: 'Layout note',
      content: '',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
      photoLayout: 'list',
    );
    expect(Note.fromMap(note.toMap()).photoLayout, 'list');

    final legacyMap = Map<String, dynamic>.from(note.toMap())
      ..remove('photoLayout');
    expect(Note.fromMap(legacyMap).photoLayout, 'strip');
  });

  test(
    'list card appearance allows full transparency and stays per type',
    () async {
      SharedPreferences.setMockInitialValues({});
      final controller = MediaListAppearanceController.instance;
      await controller.load();
      expect(controller.photoSettings, MediaListCardAppearance.defaults);
      expect(controller.videoSettings, MediaListCardAppearance.defaults);

      const transparentMatte = MediaListCardAppearance(
        frosted: false,
        opacity: 0,
      );
      await controller.saveVideo(transparentMatte);

      expect(controller.videoSettings, transparentMatte);
      expect(controller.photoSettings, MediaListCardAppearance.defaults);

      await controller.load();
      expect(controller.videoSettings, transparentMatte);
      expect(controller.photoSettings, MediaListCardAppearance.defaults);
      expect(
        MediaListCardAppearance.fromJson(transparentMatte.toJson()),
        transparentMatte,
      );
    },
  );

  test(
    'list card thumbnail shape and shadow stay separate from card',
    () async {
      SharedPreferences.setMockInitialValues({});
      final appearance = MediaListCardAppearance.defaults.copyWith(
        thumbnailSize: 120,
        thumbnailCorner: MediaThumbnailCorner.circle,
      );
      expect(appearance.thumbnailSize, 120);
      expect(appearance.thumbnailRadius, 60);
      expect(appearance.thumbnailCorner, MediaThumbnailCorner.circle);
      expect(MediaListCardAppearance.fromJson(appearance.toJson()), appearance);
      expect(
        appearance
            .copyWith(thumbnailCorner: MediaThumbnailCorner.sharp)
            .thumbnailRadius,
        0,
      );

      final photoList = PhotoListCardShadowController.instance;
      final videoList = VideoListCardShadowController.instance;
      await photoList.load();
      await videoList.load();
      await PhotoShadowController.instance.load();
      final basePhotoCard = PhotoShadowController.instance.settings;

      final listShadow = photoList.settings.copyWith(
        borderRadius: 44,
        blurRadius: 12,
        offsetY: 6,
      );
      await photoList.save(listShadow);
      expect(photoList.settings.borderRadius, 44);
      expect(videoList.settings, isNot(listShadow));
      // Kart (şerit) fotoğraf gölgesi liste dikdörtgeninden etkilenmez.
      expect(PhotoShadowController.instance.settings, basePhotoCard);

      await photoList.load();
      expect(photoList.settings.borderRadius, 44);
      expect(photoList.settings.blurRadius, 12);
      expect(photoList.settings.offsetY, 6);
    },
  );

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

    // Kapsam: "Tüm notlar"
    final allScope = find.text('Tüm notlar');
    await tester.ensureVisible(allScope);
    await tester.pumpAndSettle();
    await tester.tap(allScope);
    await tester.pumpAndSettle();

    // Tam değer girişini aç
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

    // Kare kilidini kapat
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

    // Hedef: Video (SegmentedButton içindeki label)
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
    expect(preferences.getString('note_editor_photo_size'), isNull);
  });

  test('corner overlay insets keep controls inside rounded cards', () {
    // Küçük yarıçapta kenar boşluğu kadar içeride durur.
    expect(
      mediaCircularOverlayInset(
        radius: 16,
        cardWidth: 210,
        cardHeight: 210,
        overlayDiameter: 30,
      ),
      8,
    );
    // Tam dairede (210 px kare fotoğrafta yarıçap 105) bindirmenin merkezi
    // yay merkezine en fazla (R - yarıçap - boşluk) uzaklıkta kalır.
    for (final radius in [60.0, 105.0, 256.0]) {
      const size = 210.0;
      const diameter = 30.0;
      const margin = 8.0;
      final inset = mediaCircularOverlayInset(
        radius: radius,
        cardWidth: size,
        cardHeight: size,
        overlayDiameter: diameter,
        margin: margin,
      );
      final r = radius.clamp(0.0, size / 2);
      final center = inset + diameter / 2;
      if (r > diameter / 2 + margin) {
        final distance = (r - center) * 1.41421356237;
        expect(distance + diameter / 2 + margin, lessThanOrEqualTo(r + 1e-6));
      } else {
        expect(inset, margin);
      }
    }
    // İlaç biçimli sayaç rozeti de köşe yayının içinde kalır.
    final boxInset = mediaBoxOverlayInset(
      radius: 105,
      cardWidth: 210,
      cardHeight: 210,
    );
    expect(boxInset, greaterThan(8));
    expect((105 - boxInset) * 1.41421356237 + 8, lessThanOrEqualTo(105 + 1e-6));
  });

  testWidgets('video target saves only video corner settings', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () => showPhotoSizeSheet(
                  context,
                  initialWidth: 210,
                  initialHeight: 210,
                ),
                child: const Text('Aç'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Aç'));
    await tester.pumpAndSettle();

    final sheet = find.byType(PhotoSizeSheet);
    final videoTarget = find.descendant(
      of: sheet,
      matching: find.text('Video'),
    );
    await tester.ensureVisible(videoTarget);
    await tester.pumpAndSettle();
    await tester.tap(videoTarget);
    await tester.pumpAndSettle();

    final cornerSlider = find
        .descendant(
          of: find.byType(CornerControls),
          matching: find.byType(Slider),
        )
        .first;
    await tester.ensureVisible(cornerSlider);
    await tester.pumpAndSettle();
    await tester.drag(cornerSlider, const Offset(90, 0));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Uygula'));
    await tester.pumpAndSettle();

    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString('video_card_shadow_settings_v1'), isNotNull);
    expect(preferences.getString('photo_shadow_settings_v1'), isNull);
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
