/// Text formatting shared by every screen. Each function mirrors a small piece
/// of the Compose build so lists, rows and the player show identical strings.
library;

import 'models.dart';

/// `%d:%02d` over seconds, as the player sheet prints it.
String formatClock(int seconds) {
  if (seconds < 0) seconds = 0;
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}

/// `%d:%02d` over milliseconds, as every track row prints it.
String formatMillis(int ms) {
  if (ms <= 0) return '';
  return '${ms ~/ 60000}:${((ms ~/ 1000) % 60).toString().padLeft(2, '0')}';
}

/// A track's length in seconds: the exact millisecond field first, the
/// "m:ss" label as the fallback.
int secondsOf(Track t) {
  if (t.ms > 0) return t.ms ~/ 1000;
  final parts = t.dur.split(':');
  if (parts.length == 2) {
    return (int.tryParse(parts[0]) ?? 0) * 60 + (int.tryParse(parts[1]) ?? 0);
  }
  return 0;
}

/// 53200 → "5.3万", 1_600_000_000? → "16亿", small numbers stay as-is.
String formatPlays(int n) {
  if (n >= 100000000) return '${n ~/ 100000000}亿';
  if (n >= 10000) return '${n ~/ 10000}万';
  if (n > 0) return '$n';
  return '0';
}

/// File sizes for cloud uploads, with one decimal on GB/MB.
String formatBytes(int n) {
  if (n >= 1024 * 1024 * 1024) {
    return '${(n / (1024.0 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }
  if (n >= 1024 * 1024) {
    return '${(n / (1024.0 * 1024)).toStringAsFixed(1)} MB';
  }
  if (n > 0) return '${n ~/ 1024} KB';
  return '';
}

/// Java's String.hashCode, needed to derive the exact same fallback gradient
/// colours the Compose build used for a given seed.
int javaStringHash(String value) {
  var hash = 0;
  for (final unit in value.codeUnits) {
    hash = (hash * 31 + unit) & 0xFFFFFFFF;
  }
  if (hash >= 0x80000000) hash -= 0x100000000;
  return hash;
}
