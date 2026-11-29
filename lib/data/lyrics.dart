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
  const Lyrics({
    required this.lines,
    this.message,
    this.translations = const <LyricLine>[],
  });

  final List<LyricLine> lines;

  /// A second, translated LRC aligned to [lines] by timestamp. Empty when the
  /// song has none, which is the common case for originals.
  final List<LyricLine> translations;

  /// Shown when there is no timed text, e.g. an instrumental or a failed fetch.
  final String? message;

  bool get isEmpty => lines.isEmpty;

  bool get hasTranslations => translations.isNotEmpty;

  /// The translation stamped exactly at [atMs], if any. NetEase keeps the two
  /// files line-for-line, so an exact match is enough and a stray entry is
  /// never mis-assigned.
  String? translationAt(int atMs) {
    for (final t in translations) {
      if (t.atMs == atMs) return t.text;
      if (t.atMs > atMs) break;
    }
    return null;
  }

  /// Attaches the translated file, matching its stamps to the ones kept here.
  Lyrics withTranslations(Lyrics? translated) {
    if (translated == null || translated.lines.isEmpty) return this;
    final kept = <LyricLine>[];
    for (final t in translated.lines) {
      for (final line in lines) {
        if (line.atMs == t.atMs) {
          kept.add(t);
          break;
        }
      }
    }
    return Lyrics(
      lines: lines,
      message: message,
      translations: kept,
    );
  }

  factory Lyrics.empty([String message = '暂无歌词']) =>
      Lyrics(lines: const <LyricLine>[], message: message);

  static final RegExp _stamp = RegExp(r'\[(\d+):(\d+(?:\.\d+)?)\]');

  /// "作词 : …", "作曲：…" — the credits at the top of an LRC are not lyrics.
  static final RegExp _credit = RegExp(
    r'^\s*(作词|作曲|编曲|制作人|监制|混音|母带|和声|演唱|歌手|出品|录音|'
    r'吉他|贝斯|鼓|键盘|弦乐|封面|翻译|校对|词|曲)\s*[:：]',
  );

  /// Parses LRC into ascending timed lines. Duplicate timestamps are kept in
  /// source order, so a translation can be placed directly after its original.
  factory Lyrics.parse(String raw) {
    final out = <LyricLine>[];
    var instrumental = false;
    for (final source in raw.split('\n')) {
      final line = source.replaceAll('\r', '').trim();
      if (line.isEmpty) continue;
      final stamps = _stamp.allMatches(line);
      if (stamps.isEmpty) continue;
      var text = line.substring(stamps.last.end).trim();
      if (text.isEmpty || text == '//') continue;
      if (_credit.hasMatch(text)) continue;
      if (text == '纯音乐，请欣赏') {
        instrumental = true;
        continue;
      }
      for (final match in stamps) {
        final minutes = int.tryParse(match.group(1) ?? '');
        final seconds = double.tryParse(match.group(2) ?? '');
        if (minutes == null || seconds == null) continue;
        out.add(LyricLine((minutes * 60 + seconds) * 1000 ~/ 1, text));
      }
    }
    if (out.isEmpty) {
      return Lyrics.empty(instrumental ? '纯音乐，请欣赏' : '暂无歌词');
    }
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
