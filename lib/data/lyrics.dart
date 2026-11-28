/// Timed lyrics returned by the public `/api/song/lyric` endpoint.
///
/// The endpoint speaks LRC: a line carries one or more `[mm:ss.xx]` stamps
/// followed by its text. Metadata such as `[ti:…]` has no timestamp and is
/// ignored. NetEase also answers `nolyric: true` for instrumentals.
library;

class LyricLine {
  const LyricLine(this.atMs, this.text);

  final int atMs;
  final String text;
}

class Lyrics {
  const Lyrics({required this.lines, this.message});

  final List<LyricLine> lines;

  /// Shown when there is no timed text, e.g. an instrumental or a failed fetch.
  final String? message;

  bool get isEmpty => lines.isEmpty;

  factory Lyrics.empty([String message = '暂无歌词']) =>
      Lyrics(lines: const <LyricLine>[], message: message);

  static final RegExp _stamp = RegExp(r'\[(\d+):(\d+(?:\.\d+)?)\]');

  /// Parses LRC into ascending timed lines. Duplicate timestamps are kept in
  /// source order, so a translation can be placed directly after its original.
  factory Lyrics.parse(String raw) {
    final out = <LyricLine>[];
    for (final source in raw.split('\n')) {
      final line = source.replaceAll('\r', '').trim();
      if (line.isEmpty) continue;
      final stamps = _stamp.allMatches(line);
      if (stamps.isEmpty) continue;
      var text = line.substring(stamps.last.end).trim();
      if (text.isEmpty || text == '//') continue;
      for (final match in stamps) {
        final minutes = int.tryParse(match.group(1) ?? '');
        final seconds = double.tryParse(match.group(2) ?? '');
        if (minutes == null || seconds == null) continue;
        out.add(LyricLine((minutes * 60 + seconds) * 1000 ~/ 1, text));
      }
    }
    if (out.isEmpty) return Lyrics.empty();
    out.sort((a, b) => a.atMs.compareTo(b.atMs));
    return Lyrics(lines: out);
  }

  /// Index of the line playing at [positionMs], or -1 before the first line.
  int indexAt(int positionMs) {
    if (lines.isEmpty) return -1;
    var low = 0;
    var high = lines.length - 1;
    var found = -1;
    while (low <= high) {
      final mid = (low + high) >> 1;
      if (lines[mid].atMs <= positionMs) {
        found = mid;
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    return found;
  }
}
