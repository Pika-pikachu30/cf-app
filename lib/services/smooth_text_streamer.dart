import 'dart:async';

/// Smoothly reveals incoming SSE text chunks at 60fps so responses glide
/// character-by-character instead of jumping in jagged network bursts,
/// while releasing short LaTeX math tokens atomically to prevent raw `$...$`
/// flicker during streaming.
class SmoothTextStreamer {
  final void Function(String visibleText) onUpdate;
  final void Function(String fullText)? onDone;
  final void Function(String errorMessage)? onError;

  final StringBuffer _visible = StringBuffer();
  final StringBuffer _queue = StringBuffer();
  int _queueOffset = 0;
  int _mathHoldTicks = 0;

  StreamSubscription<String>? _sub;
  Timer? _timer;
  bool _sourceFinished = false;
  bool _disposed = false;

  SmoothTextStreamer({
    required this.onUpdate,
    this.onDone,
    this.onError,
  });

  void start(Stream<String> stream) {
    _sub = stream.listen(
      (chunk) {
        if (_disposed || chunk.isEmpty) return;
        _queue.write(chunk);
        _ensureTimer();
      },
      onError: (Object err) {
        if (_disposed) return;
        _stop();
        final msg = err.toString().replaceFirst('Exception: ', '');
        onError?.call(msg);
      },
      onDone: () {
        _sourceFinished = true;
        if (_remaining <= 0 && !_disposed) {
          _stop();
          onDone?.call(_visible.toString());
        } else if (!_disposed) {
          _ensureTimer();
        }
      },
      cancelOnError: true,
    );
  }

  void _ensureTimer() {
    if (_timer != null || _disposed) return;
    _timer = Timer.periodic(const Duration(milliseconds: 16), (_) => _tick());
  }

  int get _remaining => _queue.length - _queueOffset;

  /// If [raw] at [_queueOffset] opens a LaTeX math span (`$...$`, `$$...$$`,
  /// `\(...\)`, or `\[...\]`), returns:
  /// - `> 0`: the exact end index (exclusive) of the complete math token so it
  ///   can be released atomically as rendered LaTeX.
  /// - `-1`: opening delimiter is present and looks like math, but the closing
  ///   delimiter has not arrived yet (caller may hold briefly for the next chunk).
  /// - `0`: not a math opener; proceed with normal character pacing.
  int _inspectMathToken(String raw, int start) {
    final len = raw.length;
    if (start >= len) return 0;

    final ch = raw[start];
    if (ch == r'$') {
      // Display math $$...$$
      if (start + 1 < len && raw[start + 1] == r'$') {
        final close = raw.indexOf(r'$$', start + 2);
        if (close != -1) return close + 2;
        return -1;
      }
      // Single $...$ — ignore `$ ` (e.g. currency/space) or standalone end of stream
      if (start + 1 < len) {
        final next = raw[start + 1];
        if (next == ' ' || next == '\t' || next == '\n') return 0;
      } else if (_sourceFinished) {
        return 0;
      }

      // Scan forward on the same line for unescaped closing `$`
      for (int i = start + 1; i < len; i++) {
        final c = raw[i];
        if (c == '\n') return 0; // Not valid inline math
        if (c == r'\' && i + 1 < len) {
          i++; // Skip escaped char like `\$`
          continue;
        }
        if (c == r'$') {
          // Ensure char right before closing `$` is not whitespace
          if (i > start + 1 && raw[i - 1] != ' ' && raw[i - 1] != '\t') {
            return i + 1;
          }
          return 0;
        }
      }
      return -1;
    }

    if (ch == r'\' && start + 1 < len) {
      final next = raw[start + 1];
      if (next == '(') {
        final close = raw.indexOf(r'\)', start + 2);
        return close != -1 ? close + 2 : -1;
      }
      if (next == '[') {
        final close = raw.indexOf(r'\]', start + 2);
        return close != -1 ? close + 2 : -1;
      }
    }

    return 0;
  }

  void _tick() {
    if (_disposed) return;
    final rem = _remaining;
    if (rem <= 0) {
      if (_sourceFinished) {
        _stop();
        onDone?.call(_visible.toString());
      }
      return;
    }

    final raw = _queue.toString();

    // Release LaTeX expressions atomically to avoid flickering raw `$...$`
    final mathEnd = _inspectMathToken(raw, _queueOffset);
    if (mathEnd > _queueOffset) {
      _mathHoldTicks = 0;
      _commitRange(raw, mathEnd);
      return;
    }
    if (mathEnd == -1 && !_sourceFinished && rem < 140 && _mathHoldTicks < 18) {
      // Wait briefly (~up to 280ms) for the closing delimiter chunk to arrive
      _mathHoldTicks++;
      return;
    }
    _mathHoldTicks = 0;

    // Adaptive pacing: silky 1-2 chars/frame for small buffers, smoothly
    // speeds up on large bursts so rendering stays responsive and never lags.
    final int take;
    if (rem <= 24) {
      take = 1;
    } else if (rem <= 70) {
      take = 2;
    } else if (rem <= 160) {
      take = 4;
    } else {
      take = (rem / 24).ceil();
    }

    int safeEnd = (_queueOffset + take).clamp(0, raw.length);

    // Stop right BEFORE a math opener inside this slice so the next frame
    // inspects and releases that math token cleanly without splitting `$...$`.
    for (int i = _queueOffset + 1; i < safeEnd; i++) {
      final c = raw[i];
      if (c == r'$' ||
          (c == r'\' &&
              i + 1 < raw.length &&
              (raw[i + 1] == '(' || raw[i + 1] == '['))) {
        safeEnd = i;
        break;
      }
    }

    // Avoid splitting a UTF-16 surrogate pair (e.g. emoji) across frames
    if (safeEnd < raw.length) {
      final codeUnit = raw.codeUnitAt(safeEnd - 1);
      if (codeUnit >= 0xD800 && codeUnit <= 0xDBFF) {
        safeEnd++;
      }
    }

    _commitRange(raw, safeEnd);
  }

  void _commitRange(String raw, int safeEnd) {
    _visible.write(raw.substring(_queueOffset, safeEnd));
    _queueOffset = safeEnd;

    // Compact queue periodically so memory stays tiny on long replies
    if (_queueOffset >= _queue.length) {
      _queue.clear();
      _queueOffset = 0;
    } else if (_queueOffset > 2048) {
      final tail = raw.substring(_queueOffset);
      _queue
        ..clear()
        ..write(tail);
      _queueOffset = 0;
    }

    onUpdate(_visible.toString());
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
    _sub?.cancel();
    _sub = null;
  }

  void dispose() {
    _disposed = true;
    _stop();
  }
}
