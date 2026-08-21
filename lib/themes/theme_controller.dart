import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Holds whether the app is currently in dark or light mode, and
/// remembers the choice across restarts.
///
/// There's exactly one instance (ThemeController.instance) — the
/// app doesn't use a dependency-injection package, so this matches
/// how every other service in MindMesh (AIService, RagService, ...)
/// is used directly rather than through Provider/Riverpod.
class ThemeController extends ChangeNotifier {
  ThemeController._();

  static final ThemeController instance = ThemeController._();

  static const _prefsKey = 'mindmesh_theme_mode';

  bool _isDark = true;
  bool _loaded = false;

  bool get isDark => _isDark;

  /// Reads the saved preference, if any. Safe to call more than
  /// once — only the first call does anything. Defaults to dark
  /// mode (MindMesh's original look) if nothing has been saved yet,
  /// or if preferences can't be read for some reason.
  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;

    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefsKey);

      if (saved == 'light') {
        _isDark = false;
        notifyListeners();
      } else if (saved == 'dark') {
        _isDark = true;
        notifyListeners();
      }
    } catch (e) {
      print('Could not load saved theme, using dark: $e');
    }
  }

  Future<void> setDark(bool value) async {
    if (_isDark == value) return;

    _isDark = value;
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, value ? 'dark' : 'light');
    } catch (e) {
      // Best-effort — the toggle still works for the rest of this
      // session even if the choice can't be remembered for next
      // time.
      print('Could not save theme preference: $e');
    }
  }

  Future<void> toggle() => setDark(!_isDark);
}
