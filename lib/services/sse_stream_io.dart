import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;

/// Streams SSE `data: {"chunk": "..."}` events over HTTP POST on IO platforms.
Stream<String> streamSsePost({
  required String url,
  required Map<String, String> headers,
  required String body,
}) async* {
  final client = http.Client();
  try {
    final req = http.Request('POST', Uri.parse(url))
      ..headers.addAll(headers)
      ..body = body;

    final response = await client
        .send(req)
        .timeout(const Duration(seconds: 60));

    if (response.statusCode != 200) {
      final errBody = await response.stream.bytesToString();
      throw Exception(_extractDetail(errBody, response.statusCode));
    }

    final lines = response.stream
        .transform(utf8.decoder)
        .transform(const LineSplitter());

    await for (final rawLine in lines) {
      final line = rawLine.trim();
      if (!line.startsWith('data:')) continue;
      final dataStr = line.substring(5).trim();
      if (dataStr.isEmpty) continue;

      final decoded = jsonDecode(dataStr);
      if (decoded is Map<String, dynamic>) {
        if (decoded['error'] != null) {
          throw Exception(decoded['error'].toString());
        }
        final chunk = decoded['chunk'];
        if (chunk is String && chunk.isNotEmpty) {
          yield chunk;
        }
        if (decoded['done'] == true) {
          break;
        }
      }
    }
  } finally {
    client.close();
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
