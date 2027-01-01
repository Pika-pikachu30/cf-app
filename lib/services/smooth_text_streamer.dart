import 'dart:async';

/// Smoothly reveals incoming SSE text chunks at 60fps so responses glide
/// character-by-character instead of jumping in jagged network bursts.
class SmoothTextStreamer {
  final void Function(String visibleText) onUpdate;
  final void Function(String fullText)? onDone;
  final void Function(String errorMessage)? onError;

  final StringBuffer _visible = StringBuffer();
  final StringBuffer _queue = StringBuffer();
  int _queueOffset = 0;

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

    final end = (_queueOffset + take).clamp(0, _queue.length);
    final raw = _queue.toString();
    // Avoid splitting a UTF-16 surrogate pair (e.g. emoji) across frames
    int safeEnd = end;
    if (safeEnd < raw.length) {
      final codeUnit = raw.codeUnitAt(safeEnd - 1);
      if (codeUnit >= 0xD800 && codeUnit <= 0xDBFF) {
        safeEnd++;
      }
    }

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
