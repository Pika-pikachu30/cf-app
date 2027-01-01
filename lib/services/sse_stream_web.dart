import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'package:web/web.dart' as web;

/// True real-time SSE streaming on Flutter Web via browser Fetch ReadableStream
/// (avoids XMLHttpRequest buffering in package:http's BrowserClient).
Stream<String> streamSsePost({
  required String url,
  required Map<String, String> headers,
  required String body,
}) async* {
  final jsHeaders = web.Headers();
  headers.forEach((k, v) => jsHeaders.append(k, v));

  final response = await web.window
      .fetch(
        url.toJS,
        web.RequestInit(
          method: 'POST',
          headers: jsHeaders,
          body: body.toJS,
        ),
      )
      .toDart;

  if (!response.ok) {
    final errText = (await response.text().toDart).toDart;
    throw Exception(_extractDetail(errText, response.status));
  }

  final readableBody = response.body;
  if (readableBody == null) {
    throw Exception("Empty streaming response body");
  }

  final reader =
      readableBody.getReader() as web.ReadableStreamDefaultReader;

  // Incremental UTF-8 decoder handles multi-byte characters split across chunks
  final textBuffer = StringBuffer();
  final utf8Sink = const Utf8Decoder(allowMalformed: true)
      .startChunkedConversion(
          StringConversionSink.fromStringSink(textBuffer));

  String pendingLine = '';
  try {
    while (true) {
      final result = await reader.read().toDart;
      if (result.done) break;

      final value = result.value;
      if (value != null) {
        final bytes = (value as JSUint8Array).toDart;
        utf8Sink.add(bytes);
        final decoded = textBuffer.toString();
        textBuffer.clear();

        if (decoded.isEmpty) continue;
        pendingLine += decoded;

        int nlIndex;
        while ((nlIndex = pendingLine.indexOf('\n')) != -1) {
          final rawLine = pendingLine.substring(0, nlIndex).trim();
          pendingLine = pendingLine.substring(nlIndex + 1);
          if (!rawLine.startsWith('data:')) continue;
          final dataStr = rawLine.substring(5).trim();
          if (dataStr.isEmpty) continue;

          final parsed = jsonDecode(dataStr);
          if (parsed is Map<String, dynamic>) {
            if (parsed['error'] != null) {
              throw Exception(parsed['error'].toString());
            }
            final chunk = parsed['chunk'];
            if (chunk is String && chunk.isNotEmpty) {
              yield chunk;
            }
            if (parsed['done'] == true) {
              return;
            }
          }
        }
      }
    }
    utf8Sink.close();
  } finally {
    try {
      await reader.cancel().toDart;
    } catch (_) {}
  }
}

String _extractDetail(String body, int statusCode) {
  try {
    final decoded = jsonDecode(body);
    if (decoded is Map<String, dynamic> && decoded['detail'] != null) {
      return decoded['detail'].toString();
    }
  } catch (_) {}
  return "HTTP $statusCode";
}
