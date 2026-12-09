import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/constants/app_constants.dart';
import 'api/api_service.dart';

class ChatbotService {
  ChatbotService({http.Client? client})
    : _client = client ?? http.Client(),
      _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;

  void close() {
    if (_ownsClient) _client.close();
  }

  Future<String> sendMessage(String message) async {
    final trimmedMessage = message.trim();
    if (trimmedMessage.isEmpty) {
      throw const ApiException('Enter a message first.');
    }

    late final http.Response response;
    try {
      response = await _client
          .post(
            Uri.parse(AppConstants.chatbotMessageUrl),
            headers: const {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'message': trimmedMessage}),
          )
          .timeout(const Duration(seconds: 30));
    } on Exception catch (error) {
      throw ApiException('Could not reach the chatbot: $error');
    }

    final body = response.body.trim();
    dynamic decoded;
    if (body.isNotEmpty) {
      try {
        decoded = jsonDecode(body);
      } on FormatException {
        if (response.statusCode >= 200 && response.statusCode < 300) {
          return body;
        }
      }
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = _extractText(decoded);
      throw ApiException(
        message ?? 'Chatbot request failed (HTTP ${response.statusCode}).',
      );
    }

    final reply = _extractText(decoded);
    if (reply == null) {
      throw const ApiException('The chatbot returned an empty response.');
    }
    return reply;
  }

  String? _extractText(dynamic value, [int depth = 0]) {
    if (depth > 4) return null;
    if (value is String) {
      final text = value.trim();
      return text.isEmpty ? null : text;
    }
    if (value is! Map) return null;

    for (final key in const [
      'reply',
      'answer',
      'response',
      'content',
      'text',
      'output',
      'message',
    ]) {
      final entry = value.entries.where(
        (entry) => entry.key.toString().toLowerCase() == key,
      );
      if (entry.isNotEmpty) {
        final text = _extractText(entry.first.value, depth + 1);
        if (text != null) return text;
      }
    }

    for (final key in const ['data', 'result']) {
      final entry = value.entries.where(
        (entry) => entry.key.toString().toLowerCase() == key,
      );
      if (entry.isNotEmpty) {
        final text = _extractText(entry.first.value, depth + 1);
        if (text != null) return text;
      }
    }
    return null;
  }
}
