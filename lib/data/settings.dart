/// The quality the player asks NetEase for. Lossless and Hi-Res come back as
/// flac on a VIP account and quietly degrade to 320k mp3 on a free one.
library;

import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'platform.dart';

enum Quality {
  standard('standard', '标准'),
  higher('higher', '较高'),
  exhigh('exhigh', '极高'),
  lossless('lossless', '无损'),
  hires('hires', 'Hi-Res');

  const Quality(this.level, this.label);

  final String level;
  final String label;

  Quality get next => Quality.values[(index + 1) % Quality.values.length];
}

class SettingsStore {
  static const String _kQuality = 'mygo.quality';
  static const String _kDark = 'mygo.dark';
  static const String _kForYou = 'mygo.forYou';
  static const String _kHome = 'mygo.home';
  static const String _kTheme = 'mygo.theme';
  static const String _kGame = 'mygo.game';
  static const String _kGameLevel = 'mygo.game.level';

  static Quality quality = Quality.exhigh;

  /// 0 light, 1 dark, 2 follow the system.
  static int themeMode = 0;
  static bool dark = false;

  /// Which page the top capsule is showing. The old build only had the two-way
  /// 资料库 / 为你推荐 switch; [load] folds that value into the four-way mode.
  static HomeMode home = HomeMode.library;

  /// Game mode only decides whether the capsule wears its gamepad button; it
  /// never changes how the library behaves.
  static bool game = false;

  /// The chart tier the game last played, as [GameLevel]'s index.
  static int gameLevel = 0;

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    dark = prefs.getBool(_kDark) ?? false;
    themeMode = prefs.getInt(_kTheme) ?? (dark ? 1 : 0);
    dark = themeMode == 1;
    final savedHome = prefs.getString(_kHome);
    if (savedHome != null) {
      for (final mode in HomeMode.values) {
        if (mode.name == savedHome) {
          home = mode;
          break;
        }
      }
    } else {
      // First launch after this update: the old two-way switch still says which
      // page the listener left the app on.
      home = (prefs.getBool(_kForYou) ?? false)
          ? HomeMode.recommend
          : HomeMode.library;
    }
    game = prefs.getBool(_kGame) ?? false;
    gameLevel = prefs.getInt(_kGameLevel) ?? 0;
    final level = prefs.getString(_kQuality);
    if (level != null) {
      quality = _byLevel(level);
      return;
    }
    // First launch after an update: inherit the Compose build's choice.
    final legacy = await PlatformBridge.legacyQuality();
    if (legacy != null) {
      quality = _byLevel(legacy);
      await save(quality);
    }
  }

  static Future<void> save(Quality q) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kQuality, q.level);
  }

  static Future<void> saveDark(bool value) async {
    dark = value;
    themeMode = value ? 1 : 0;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kDark, value);
    await prefs.setInt(_kTheme, themeMode);
  }

  static Future<void> saveTheme(int mode) async {
    themeMode = mode;
    dark = mode == 1;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kTheme, mode);
    await prefs.setBool(_kDark, dark);
  }

  static Future<void> saveHome(HomeMode mode) async {
    home = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kHome, mode.name);
    // Keep the old switch in step: a downgraded build reads it.
    await prefs.setBool(_kForYou, mode == HomeMode.recommend);
  }

  static Future<void> saveGame(bool value) async {
    game = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kGame, value);
  }

  static Future<void> saveGameLevel(int value) async {
    gameLevel = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kGameLevel, value);
  }

  static Quality _byLevel(String level) => Quality.values.firstWhere(
    (q) => q.level == level,
    orElse: () => Quality.exhigh,
  );
}
