/// One-shot mascot clips: an animated WebP with a transparent background,
/// played once from its first frame (see `tool/panda_art/make_cheer.py`).
library;

import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// The bytes of a clip and how long it plays.
class PandaClipData {
  const PandaClipData(this.bytes, this.duration);

  final Uint8List bytes;
  final Duration duration;

  static final _cache = <String, Future<PandaClipData?>>{};

  /// Loads [asset] once; null when it is not bundled or is not an animated WebP.
  static Future<PandaClipData?> load(String asset) => _cache[asset] ??= () async {
        try {
          final data = await rootBundle.load(asset);
          final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
          final duration = webpAnimationDuration(bytes);
          return duration == null ? null : PandaClipData(bytes, duration);
        } catch (_) {
          return null;
        }
      }();
}

/// Play time of an animated WebP (the sum of its frame durations), or null
/// when [bytes] is not one.
Duration? webpAnimationDuration(Uint8List bytes) {
  String tag(int at) => String.fromCharCodes(bytes, at, at + 4);
  if (bytes.length < 12 || tag(0) != 'RIFF' || tag(8) != 'WEBP') return null;
  final data = ByteData.sublistView(bytes);
  var ms = 0;
  var frames = 0;
  var at = 12;
  while (at + 8 <= bytes.length) {
    final size = data.getUint32(at + 4, Endian.little);
    // ANMF payload: x, y, width, height, duration (3 bytes each), flags.
    if (tag(at) == 'ANMF' && at + 23 <= bytes.length) {
      ms += data.getUint8(at + 20) | data.getUint8(at + 21) << 8 | data.getUint8(at + 22) << 16;
      frames++;
    }
    at += 8 + size + (size & 1);
  }
  return frames == 0 ? null : Duration(milliseconds: ms);
}

/// Plays [clips] once, back to back without a gap, bottom-centred in its box,
/// and holds the last frame. Paints nothing until the first frame is decoded.
/// Give it a new [Key] to play again from the start.
class PandaClip extends StatefulWidget {
  const PandaClip({super.key, required this.clips, this.onError});

  final List<PandaClipData> clips;

  /// A clip could not be decoded.
  final VoidCallback? onError;

  @override
  State<PandaClip> createState() => _PandaClipState();
}

class _PandaClipState extends State<PandaClip> {
  List<ui.Codec> _codecs = const [];
  int _playing = 0; // index into [_codecs]
  int _shown = 0; // frames shown of the playing codec
  bool _started = false;
  ui.Image? _frame;
  Timer? _timer;
  final _clock = Stopwatch();
  Duration _due = Duration.zero; // when the frame after the shown one is due

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      // Opening a codec decodes nothing yet, so all are ready before the first frame.
      final codecs = <ui.Codec>[];
      for (final clip in widget.clips) {
        codecs.add(await ui.instantiateImageCodec(clip.bytes));
        if (!mounted) {
          for (final c in codecs) {
            c.dispose();
          }
          return;
        }
      }
      _codecs = codecs;
      await _next();
    } catch (_) {
      if (mounted) widget.onError?.call();
    }
  }

  Future<void> _next() async {
    if (_playing >= _codecs.length) return;
    final codec = _codecs[_playing];
    final ui.FrameInfo info;
    try {
      info = await codec.getNextFrame();
    } catch (_) {
      if (mounted && !_started) widget.onError?.call();
      return;
    }
    if (!mounted) {
      info.image.dispose();
      return;
    }
    if (!_started) _clock.start();
    _started = true;
    final old = _frame;
    setState(() {
      _frame = info.image;
      _shown++;
    });
    old?.dispose(); // RawImage keeps its own handle
    if (_shown >= codec.frameCount) {
      _playing++;
      _shown = 0;
      if (_playing >= _codecs.length) return;
    }
    _due += info.duration;
    final wait = _due - _clock.elapsed;
    _timer = Timer(wait.isNegative ? Duration.zero : wait, _next);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _frame?.dispose();
    for (final c in _codecs) {
      c.dispose();
    }
    _codecs = const [];
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RawImage(
      image: _frame,
      fit: BoxFit.contain,
      alignment: Alignment.bottomCenter,
      filterQuality: FilterQuality.medium,
    );
  }
}
