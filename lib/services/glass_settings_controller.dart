import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Uygulamadaki tüm buzlu cam (frosted glass) yüzeylerin saydamlığını
/// tek yerden yönetir.
///
/// Değerler `SharedPreferences` içinde saklanır; ana sayfadaki mevcut
/// anahtarlar korunur, böylece eski ayarlar kaybolmaz.
class GlassSettingsController extends ChangeNotifier {
  GlassSettingsController._();

  static final GlassSettingsController instance = GlassSettingsController._();

  static const String _drawerKey = 'home_drawer_opacity';
  static const String _sheetKey = 'home_bottom_sheet_opacity';
  static const String _dialogKey = 'home_dialog_opacity';
  static const String _panelKey = 'home_glass_panel_opacity';

  static const double defaultDrawerOpacity = 0.6;
  static const double defaultSheetOpacity = 0.6;
  static const double defaultDialogOpacity = 0.7;
  static const double defaultPanelOpacity = 0.66;

  static const double minOpacity = 0.1;
  static const double maxOpacity = 1.0;

  double _drawerOpacity = defaultDrawerOpacity;
  double _sheetOpacity = defaultSheetOpacity;
  double _dialogOpacity = defaultDialogOpacity;
  double _panelOpacity = defaultPanelOpacity;

  /// Çekmece menüsü (sandviç menü).
  double get drawerOpacity => _drawerOpacity;

  /// Alt menüler ve sayfalar.
  double get sheetOpacity => _sheetOpacity;

  /// Diyaloglar / pencereler.
  double get dialogOpacity => _dialogOpacity;

  /// Cam paneller ve kartlar (ör. AI indeks listesi).
  double get panelOpacity => _panelOpacity;

  Future<void> load() async {
    final preferences = await SharedPreferences.getInstance();
    _drawerOpacity = preferences.getDouble(_drawerKey) ?? defaultDrawerOpacity;
    _sheetOpacity = preferences.getDouble(_sheetKey) ?? defaultSheetOpacity;
    _dialogOpacity = preferences.getDouble(_dialogKey) ?? defaultDialogOpacity;
    _panelOpacity = preferences.getDouble(_panelKey) ?? defaultPanelOpacity;
    notifyListeners();
  }

  Future<void> setDrawerOpacity(double value) async {
    _drawerOpacity = _clamp(value);
    notifyListeners();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setDouble(_drawerKey, _drawerOpacity);
  }

  Future<void> setSheetOpacity(double value) async {
    _sheetOpacity = _clamp(value);
    notifyListeners();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setDouble(_sheetKey, _sheetOpacity);
  }

  Future<void> setDialogOpacity(double value) async {
    _dialogOpacity = _clamp(value);
    notifyListeners();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setDouble(_dialogKey, _dialogOpacity);
  }

  Future<void> setPanelOpacity(double value) async {
    _panelOpacity = _clamp(value);
    notifyListeners();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setDouble(_panelKey, _panelOpacity);
  }

  Future<void> reset() async {
    _drawerOpacity = defaultDrawerOpacity;
    _sheetOpacity = defaultSheetOpacity;
    _dialogOpacity = defaultDialogOpacity;
    _panelOpacity = defaultPanelOpacity;
    notifyListeners();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setDouble(_drawerKey, _drawerOpacity);
    await preferences.setDouble(_sheetKey, _sheetOpacity);
    await preferences.setDouble(_dialogKey, _dialogOpacity);
    await preferences.setDouble(_panelKey, _panelOpacity);
  }

  double _clamp(double value) => value.clamp(minOpacity, maxOpacity);
}
