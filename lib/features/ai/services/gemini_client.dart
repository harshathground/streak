import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:streak/features/ai/data/ai_models.dart';

class GeminiException implements Exception {
  const GeminiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class GeminiFunctionCall {
  const GeminiFunctionCall({
    required this.name,
    required this.args,
  });

  final String name;
  final Map<String, dynamic> args;
}

class GeminiResponse {
  const GeminiResponse({
    required this.text,
    this.functionCalls = const [],
    this.sources = const [],
    this.rawParts = const [],
  });

  final String text;
  final List<GeminiFunctionCall> functionCalls;
  final List<AiSource> sources;
  final List<Map<String, dynamic>> rawParts;
}

typedef GeminiHttpPost = Future<({int statusCode, String body})> Function(
  Uri uri,
  Map<String, String> headers,
  String body,
);

class GeminiClient {
  GeminiClient({GeminiHttpPost? post}) : _post = post ?? _defaultPost;

  static const defaultModel = 'gemini-helium';
  static const supportedModels = [
    'gemini-helium',
    'gemini-3.8-flash',
    'gemini-3.5-flash-lite',
    'gemini-3.6-flash',
    'gemini-4-hydrogen',
  ];

  static const modelLabels = <String, String>{
    'gemini-helium': 'Gemini Helium (Recommended)',
    'gemini-3.8-flash': 'Gemini 3.8 Flash',
    'gemini-3.5-flash-lite': 'Gemini 3.5 Flash-Lite (Fastest)',
    'gemini-3.6-flash': 'Gemini 3.6 Flash',
    'gemini-4-hydrogen': 'Gemini 4 Hydrogen',
  };

  static const legacyModelMap = <String, String>{
    'gemini-2.5-flash': 'gemini-3.5-flash-lite',
    'gemini-2.5-pro': 'gemini-helium',
    'gemini-2.0-flash': 'gemini-3.5-flash-lite',
  };

  static final _validModelId = RegExp(r'^[a-zA-Z0-9._-]+$');

  static String normalizeModel(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return defaultModel;
    final stripped =
        trimmed.startsWith('models/') ? trimmed.substring(7) : trimmed;
    final migrated = legacyModelMap[stripped] ?? stripped;
    if (!_validModelId.hasMatch(migrated)) return defaultModel;
    return migrated;
  }

  static const _host = 'generativelanguage.googleapis.com';
  static const _timeout = Duration(seconds: 30);

  final GeminiHttpPost _post;

  static Future<({int statusCode, String body})> _defaultPost(
    Uri uri,
    Map<String, String> headers,
    String body,
  ) async {
    final client = HttpClient()..connectionTimeout = _timeout;
    try {
      final request = await client.postUrl(uri).timeout(_timeout);
      headers.forEach(request.headers.set);
      request.add(utf8.encode(body));
      final response = await request.close().timeout(_timeout);
      final text = await utf8.decodeStream(response).timeout(_timeout);
      return (statusCode: response.statusCode, body: text);
    } finally {
      client.close(force: true);
    }
  }

  Future<GeminiResponse> generate({
    required String apiKey,
    required String model,
    required String systemInstruction,
    required List<Map<String, dynamic>> contents,
    List<Map<String, dynamic>> functionDeclarations = const [],
    bool allowWebSearch = false,
  }) async {
    final key = apiKey.trim();
    if (key.isEmpty) {
      throw const GeminiException(
        'Please add your Google Gemini API key in Settings → AI Assistant.',
      );
    }

    final safeModel = normalizeModel(model);
    final uri = Uri.https(_host, '/v1beta/models/$safeModel:generateContent');
    final headers = {
      'Content-Type': 'application/json; charset=utf-8',
      'x-goog-api-key': key,
    };

    final tools = <Map<String, dynamic>>[
      if (functionDeclarations.isNotEmpty)
        {'functionDeclarations': functionDeclarations},
      if (allowWebSearch) {'google_search': <String, dynamic>{}},
    ];

    final payload = <String, dynamic>{
      'systemInstruction': {
        'parts': [
          {'text': systemInstruction},
        ],
      },
      'contents': contents,
      if (tools.isNotEmpty) 'tools': tools,
    };

    final first = await _send(uri, headers, payload);
    if (first.statusCode == 400 &&
        allowWebSearch &&
        functionDeclarations.isNotEmpty) {
      // Some Gemini model variants reject combining google_search and function
      // declarations in a single call. Fall back cleanly to function calling.
      final fallback = Map<String, dynamic>.from(payload)
        ..['tools'] = [
          {'functionDeclarations': functionDeclarations},
        ];
      final retried = await _send(uri, headers, fallback);
      return _parse(retried);
    }
    return _parse(first);
  }

  Future<({int statusCode, String body})> _send(
    Uri uri,
    Map<String, String> headers,
    Map<String, dynamic> payload,
  ) async {
    try {
      return await _post(uri, headers, jsonEncode(payload));
    } on TimeoutException {
      throw const GeminiException(
        'The request timed out. Please check your internet connection and try again.',
      );
    } on SocketException {
      throw const GeminiException(
        'No internet connection. Connect to Wi-Fi or mobile data and try again.',
      );
    } on HandshakeException {
      throw const GeminiException(
        'Could not connect securely to Gemini. Check your device date and network.',
      );
    }
  }

  GeminiResponse _parse(({int statusCode, String body}) res) {
    final code = res.statusCode;
    if (code == 401 || code == 403) {
      throw GeminiException(
        'Your Gemini API key was rejected. Double-check it in Settings → AI Assistant.',
        statusCode: code,
      );
    }
    if (code == 429) {
      throw GeminiException(
        'Gemini rate limit reached. Wait a moment and try again.',
        statusCode: code,
      );
    }
    if (code < 200 || code >= 300) {
      String detail = '';
      try {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['error'] is Map) {
          final msg = decoded['error']['message'];
          if (msg is String && msg.trim().isNotEmpty) {
            detail = ' (${msg.trim()})';
          }
        }
      } catch (_) {}
      throw GeminiException(
        'Gemini returned an error (HTTP $code)$detail.',
        statusCode: code,
      );
    }

    dynamic decoded;
    try {
      decoded = jsonDecode(res.body);
    } catch (_) {
      throw const GeminiException('Received an unreadable response from Gemini.');
    }

    if (decoded is! Map) {
      throw const GeminiException('Unexpected response format from Gemini.');
    }

    final candidates = decoded['candidates'];
    if (candidates is! List || candidates.isEmpty) {
      return const GeminiResponse(
        text: 'I could not generate a reply for that. Please try rephrasing.',
      );
    }

    final first = Map<String, dynamic>.from(candidates.first as Map);
    final content = first['content'];
    final parts = content is Map && content['parts'] is List
        ? (content['parts'] as List)
            .whereType<Map>()
            .map((p) => Map<String, dynamic>.from(p))
            .toList()
        : const <Map<String, dynamic>>[];

    final textBuf = StringBuffer();
    final calls = <GeminiFunctionCall>[];
    for (final part in parts) {
      final text = part['text'];
      if (text is String && text.isNotEmpty) {
        if (textBuf.isNotEmpty) textBuf.write('\n');
        textBuf.write(text);
      }
      final fc = part['functionCall'];
      if (fc is Map && fc['name'] is String) {
        final args = fc['args'] is Map
            ? Map<String, dynamic>.from(fc['args'] as Map)
            : <String, dynamic>{};
        calls.add(GeminiFunctionCall(name: fc['name'] as String, args: args));
      }
    }

    final sources = <AiSource>[];
    final seenUrls = <String>{};
    final grounding = first['groundingMetadata'];
    if (grounding is Map && grounding['groundingChunks'] is List) {
      for (final chunk in grounding['groundingChunks'] as List) {
        if (chunk is! Map || chunk['web'] is! Map) continue;
        final web = chunk['web'] as Map;
        final url = web['uri'];
        final title = web['title'];
        if (url is String && url.isNotEmpty && seenUrls.add(url)) {
          sources.add(
            AiSource(
              title: title is String && title.trim().isNotEmpty
                  ? title.trim()
                  : url,
              url: url,
            ),
          );
        }
      }
    }

    return GeminiResponse(
      text: textBuf.toString().trim(),
      functionCalls: calls,
      sources: sources,
      rawParts: parts,
    );
  }
}
