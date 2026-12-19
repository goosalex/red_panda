/// Turns text shared into Red Panda into to-do items. Dart twin of
/// ios/Shared/SharedText.swift (the iOS share extension can't run Dart), used
/// by the Android share target. Keep both in step; test/shared_text_test.dart
/// runs the same cases as tool/share_text_check.
///
/// Rules:
///  - Line endings are normalised and the text trimmed.
///  - Paragraphs are separated by blank (or whitespace-only) lines.
///  - A paragraph with bullet lines (-, *, +, •, ◦, ▪, ‣, –, —, "1." / "1)", "- [ ]",
///    "- [x]", "☐", "☑", "✓" …) yields one item per bullet, marker stripped. Non-bullet
///    lines right after a bullet are continuation text of that bullet. Non-bullet lines
///    before the first bullet are a heading (dropped) when they end with ":", else an item.
///  - Without bullets anywhere, several paragraphs give one item each; a single paragraph
///    gives one item. Single newlines inside an item are joined with a space.
///  - When the text has bullets, a bullet-less paragraph ending with ":" is a heading too.
///  - Items are trimmed, runs of whitespace collapsed, empty items dropped; at most
///    [maxItems] items of at most [maxItemLength] characters.
library;

class SharedText {
  static const maxItems = 100;
  static const maxItemLength = 1000;

  static List<String> items(String text) {
    final normalised = text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll('\u2028', '\n')
        .replaceAll('\u2029', '\n\n')
        .trim();
    if (normalised.isEmpty) return const [];

    final paragraphs = _splitParagraphs(normalised);
    final hasBullets = paragraphs.any((p) => p.any((l) => bulletContent(l) != null));

    final raw = <String>[];
    for (final p in paragraphs) {
      if (p.any((l) => bulletContent(l) != null)) {
        raw.addAll(_bulletItems(p));
      } else if (hasBullets && _isHeading(p.last)) {
        continue;
      } else {
        raw.add(p.join(' '));
      }
    }

    final result = <String>[];
    for (final item in raw) {
      final clean = _collapse(item);
      if (clean.isEmpty) continue;
      final chars = clean.runes.toList();
      result.add(chars.length > maxItemLength ? String.fromCharCodes(chars.take(maxItemLength)) : clean);
      if (result.length == maxItems) break;
    }
    return result;
  }

  /// One item for a shared web link: "Page title https://…", or just the link.
  static String linkItem(String url, String? title) {
    final t = title?.trim();
    if (t == null || t.isEmpty || t == url) return url;
    final name = items(t).join(' ');
    final short = name.runes.length > 300 ? String.fromCharCodes(name.runes.take(300)) : name;
    return short.isEmpty ? url : '$short $url';
  }

  /// The text when it is a single http(s) link and nothing else.
  static String? singleWebUrl(String text) {
    final t = text.trim();
    if (t.isEmpty || t.contains(RegExp(r'\s'))) return null;
    final u = Uri.tryParse(t);
    if (u == null || !(u.scheme == 'http' || u.scheme == 'https') || u.host.isEmpty) return null;
    return t;
  }

  static List<List<String>> _splitParagraphs(String text) {
    final paragraphs = <List<String>>[];
    var current = <String>[];
    for (final line in text.split('\n')) {
      if (_isBlank(line)) {
        if (current.isNotEmpty) {
          paragraphs.add(current);
          current = [];
        }
      } else {
        current.add(line);
      }
    }
    if (current.isNotEmpty) paragraphs.add(current);
    return paragraphs;
  }

  static List<String> _bulletItems(List<String> lines) {
    final items = <String>[];
    final preamble = <String>[];
    String? current;
    void flushPreamble() {
      if (preamble.isNotEmpty) {
        items.add(preamble.join(' '));
        preamble.clear();
      }
    }

    for (final line in lines) {
      final content = bulletContent(line);
      if (content != null) {
        if (current != null) {
          items.add(current);
        } else {
          flushPreamble();
        }
        current = content;
      } else if (current != null) {
        current = '$current ${_trim(line)}';
      } else if (_isHeading(line)) {
        flushPreamble();
      } else {
        preamble.add(_trim(line));
      }
    }
    flushPreamble();
    if (current != null) items.add(current);
    return items;
  }

  static bool _isHeading(String line) {
    final t = _trim(line);
    return t.endsWith(':') || t.endsWith('：');
  }

  /// Dash-like markers need a following space ("-5 °C", "*bold*" aren't bullets).
  static const _spacedMarkers = {'-', '*', '+', '–', '—'};
  static const _glyphMarkers = {'•', '◦', '▪', '‣', '·', '●', '○', '■', '□', '▫', '▸', '►', '➤', '→'};
  static const _checkMarks = {'☐', '☑', '☒', '✓', '✔', '✗', '✘', '⬜', '✅'};

  /// The line's text without its bullet marker, or null when it isn't a bullet line.
  static String? bulletContent(String line) {
    var s = _chars(_trim(line));
    if (s.isEmpty) return null;
    final first = s.first;

    if (_spacedMarkers.contains(first)) {
      final rest = s.sublist(1);
      if (rest.isNotEmpty && !_isSpace(rest.first)) return null;
      s = rest;
    } else if (_glyphMarkers.contains(first) || _checkMarks.contains(first)) {
      s = s.sublist(1);
    } else if (_stripCheckbox(s) case final rest?) {
      return _trim(rest.join());
    } else if (_stripNumber(s) case final rest?) {
      s = rest;
    } else {
      return null;
    }
    s = s.skipWhile(_isSpace).toList();
    // "- [ ] task", "- [x] task", "• ☐ task"
    if (_stripCheckbox(s) case final rest?) {
      s = rest;
    } else if (s.isNotEmpty && _checkMarks.contains(s.first)) {
      s = s.sublist(1);
    }
    return _trim(s.join());
  }

  /// "[ ]", "[x]", "[X]", "[✓]" at the start, followed by space or end.
  static List<String>? _stripCheckbox(List<String> s) {
    if (s.length < 3 || s[0] != '[' || s[2] != ']') return null;
    if (!const {' ', 'x', 'X', '✓', '✔', '-', '/'}.contains(s[1])) return null;
    final rest = s.sublist(3);
    if (rest.isNotEmpty && !_isSpace(rest.first)) return null;
    return rest;
  }

  /// "1." / "12)" followed by whitespace (so "3.5 kg" and "1.2.3" aren't bullets).
  static List<String>? _stripNumber(List<String> s) {
    var n = 0;
    while (n < s.length && RegExp(r'^[0-9]$').hasMatch(s[n])) {
      n++;
    }
    if (n < 1 || n > 3 || n >= s.length) return null;
    if (s[n] != '.' && s[n] != ')') return null;
    final after = s.sublist(n + 1);
    if (after.isNotEmpty && !_isSpace(after.first)) return null;
    return after;
  }

  /// Characters as Unicode scalars (so "•" and "✅" are one each).
  static List<String> _chars(String s) => [for (final r in s.runes) String.fromCharCode(r)];
  static bool _isSpace(String c) => c.trim().isEmpty;
  static bool _isBlank(String line) => line.trim().isEmpty;
  static String _trim(String s) => s.trim();
  static String _collapse(String s) => s.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).join(' ');
}
