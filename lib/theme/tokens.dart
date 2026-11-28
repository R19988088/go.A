/// Design tokens, matching the desktop sidebar red, the phone spec and the
/// Compose `Tok` object one for one. The palette is mutable because the top
/// menu can flip the whole app between the light and the dark page.
library;

import 'package:flutter/painting.dart';

class Tok {
  static const Color red = Color(0xFFC73043);

  static bool dark = false;

  static Color bg = const Color(0xFFFFFFFF);
  static Color ink = const Color(0xFF141416);
  static Color muted = const Color(0xFF7C7C82);
  static Color faint = const Color(0xFFB2B2B8);
  static Color line = const Color(0x14000000);
  static Color chip = const Color(0xFFF4F4F6);
  static Color sheet = const Color(0xFF141416);

  static void apply(bool value) {
    dark = value;
    bg = dark ? const Color(0xFF0D0D0F) : const Color(0xFFFFFFFF);
    ink = dark ? const Color(0xFFF2F2F4) : const Color(0xFF141416);
    muted = dark ? const Color(0xFF9C9CA4) : const Color(0xFF7C7C82);
    faint = dark ? const Color(0xFF6E6E76) : const Color(0xFFB2B2B8);
    line = dark ? const Color(0x1AFFFFFF) : const Color(0x14000000);
    chip = dark ? const Color(0xFF1F1F24) : const Color(0xFFF4F4F6);
    sheet = dark ? const Color(0xFF08080A) : const Color(0xFF141416);
  }
}

/// A text style with the exact size, weight and (where the Compose build set
/// one) line height. Everything else keeps the platform's default metrics,
/// which is what the golden pass compares against.
TextStyle tokText(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color? color,
  double? lineHeight,
  double? letterSpacing,
}) {
  return TextStyle(
    fontSize: size,
    fontWeight: weight,
    color: color ?? Tok.ink,
    height: lineHeight == null ? null : lineHeight / size,
    letterSpacing: letterSpacing,
  );
}
