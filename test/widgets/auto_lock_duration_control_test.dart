import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:foto_notlar/widgets/auto_lock_duration_control.dart';

void main() {
  testWidgets('elle girilen tam dakika kaydedilir', (tester) async {
    int? savedMinutes;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AutoLockDurationControl(
            minutes: 1,
            maxMinutes: 1440,
            onSaved: (minutes) async => savedMinutes = minutes,
          ),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), '37');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(savedMinutes, 37);
    expect(find.text('Seçili süre: 37 dakika'), findsOneWidget);
  });

  testWidgets('sınır dışı elle giriş reddedilir', (tester) async {
    int? savedMinutes;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AutoLockDurationControl(
            minutes: 1,
            maxMinutes: 1440,
            onSaved: (minutes) async => savedMinutes = minutes,
          ),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), '1441');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(savedMinutes, isNull);
    expect(find.text('0 ile 1440 arasında girin.'), findsOneWidget);
  });

  testWidgets('slider sürüklemesi değişen süreyi kaydeder', (tester) async {
    int? savedMinutes;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AutoLockDurationControl(
            minutes: 1,
            maxMinutes: 1440,
            onSaved: (minutes) async => savedMinutes = minutes,
          ),
        ),
      ),
    );

    await tester.drag(find.byType(Slider), const Offset(80, 0));
    await tester.pumpAndSettle();

    expect(savedMinutes, isNotNull);
    expect(savedMinutes, greaterThan(1));
    expect(savedMinutes, lessThanOrEqualTo(1440));
  });
}
