import 'package:material_ui/material_ui.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/providers.dart';
import 'screens/home_screen.dart';
import 'screens/lock_screen.dart';
import 'services/alarm_service.dart';
import 'services/ai_animation_controller.dart';
import 'services/app_theme_controller.dart';
import 'services/bottom_bar_shadow_controller.dart';
import 'services/glass_settings_controller.dart';
import 'services/media_list_appearance_controller.dart';
import 'services/media_list_card_shadow_controller.dart';
import 'services/media_spacing_controller.dart';
import 'services/note_storage.dart';
import 'services/photo_shadow_controller.dart';
import 'services/security_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('tr_TR', null);
  await NoteStorage.initialize();
  await AlarmService.initialize();
  await AppThemeController.instance.load();
  await GlassSettingsController.instance.load();
  await BottomBarShadowController.instance.load();
  await PhotoShadowController.instance.load();
  await VideoShadowController.instance.load();
  await PhotoListCardShadowController.instance.load();
  await VideoListCardShadowController.instance.load();
  await MediaSpacingController.instance.load();
  await MediaListAppearanceController.instance.load();
  await AiAnimationController.instance.load();
  runApp(const ProviderScope(child: PhotoNotesApp()));
}

class PhotoNotesApp extends ConsumerWidget {
  const PhotoNotesApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = ref.watch(appThemeControllerProvider).palette;
    final brightness = palette.brightness;
    final scheme = ColorScheme.fromSeed(
      seedColor: palette.primary,
      brightness: brightness,
      primary: palette.primary,
      onPrimary:
          ThemeData.estimateBrightnessForColor(palette.primary) ==
              Brightness.dark
          ? Colors.white
          : Colors.black,
      secondary: palette.accent,
      onSecondary:
          ThemeData.estimateBrightnessForColor(palette.accent) ==
              Brightness.dark
          ? Colors.white
          : Colors.black,
      surface: palette.surface,
      onSurface: palette.text,
      onSurfaceVariant: palette.secondaryText,
      outline: palette.border,
      outlineVariant: palette.border,
      error: const Color(0xFFB3261E),
    );
    return ListenableBuilder(
      listenable: GlassSettingsController.instance,
      builder: (context, _) => MaterialApp(
        title: 'Fotoğraflı Notlar',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          brightness: brightness,
          colorScheme: scheme,
          scaffoldBackgroundColor: palette.background,
          canvasColor: palette.surface,
          cardColor: palette.surface,
          dividerColor: palette.border,
          dialogTheme: DialogThemeData(
            backgroundColor: palette.surface.withValues(alpha: 0.85),
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
          ),
          popupMenuTheme: PopupMenuThemeData(
            color: palette.surface,
            surfaceTintColor: Colors.transparent,
            elevation: 3,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          appBarTheme: AppBarTheme(
            backgroundColor: palette.surface,
            foregroundColor: palette.text,
            elevation: 0,
            scrolledUnderElevation: 1,
            centerTitle: true,
          ),
          iconTheme: IconThemeData(color: palette.secondaryText),
          // Pasif anahtarın yuvarlağı paletin açık kenar rengiyle aynı
          // olduğu için görünmüyordu; anahtar renkleri açıkça tanımlanır.
          switchTheme: SwitchThemeData(
            thumbColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.disabled)) {
                return palette.secondaryText.withValues(alpha: 0.45);
              }
              if (states.contains(WidgetState.selected)) {
                return scheme.onPrimary;
              }
              return palette.secondaryText;
            }),
            trackColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.disabled)) {
                return palette.surface.withValues(alpha: 0.5);
              }
              if (states.contains(WidgetState.selected)) {
                return scheme.primary;
              }
              return palette.surface;
            }),
            trackOutlineColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.selected)) {
                return Colors.transparent;
              }
              return palette.secondaryText.withValues(alpha: 0.4);
            }),
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: palette.surface,
            labelStyle: TextStyle(color: palette.secondaryText),
            hintStyle: TextStyle(color: palette.secondaryText),
            border: OutlineInputBorder(
              borderSide: BorderSide(color: palette.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderSide: BorderSide(color: palette.border),
            ),
          ),
        ),
        builder: (context, child) => DefaultTextStyle.merge(
          style: TextStyle(color: palette.text),
          child: child ?? const SizedBox.shrink(),
        ),
        home: const AuthGate(),
      ),
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  bool _isLoading = true;
  bool _isPinSet = false;

  @override
  void initState() {
    super.initState();
    _checkSecurity();
  }

  Future<void> _checkSecurity() async {
    final pinSet = await SecurityService.isPinSet();
    if (mounted) {
      setState(() {
        _isPinSet = pinSet;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        body: Center(
          child: CircularProgressIndicator(
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      );
    }

    if (_isPinSet) {
      return LockScreen(
        mode: LockScreenMode.unlock,
        onSuccess: () {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => const HomeScreen()),
          );
        },
      );
    } else {
      // İlk kurulum: Kullanıcıdan 4 haneli PIN belirlemesini iste
      return LockScreen(
        mode: LockScreenMode.setup,
        onSuccess: () {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => const HomeScreen()),
          );
        },
      );
    }
  }
}
