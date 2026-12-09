import 'dart:convert';

import 'package:aridocs/core/constants/app_constants.dart';
import 'package:aridocs/screens/chatbot/chatbot_screen.dart';
import 'package:aridocs/services/chat_speech_service.dart';
import 'package:aridocs/services/chatbot_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('chat speaks replies and can be muted and re-enabled', (
    tester,
  ) async {
    final spokenReplies = _FakeChatSpeechService();
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.toString(), AppConstants.chatbotMessageUrl);
      expect(request.headers['content-type'], 'application/json');
      final requestBody = jsonDecode(request.body) as Map<String, dynamic>;
      final message = requestBody['message'] as String;
      return http.Response(jsonEncode({'response': 'Reply to $message'}), 200);
    });
    final service = ChatbotService(client: client);
    addTearDown(service.close);
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(
        home: ChatbotScreen(
          chatbotService: service,
          speechService: spokenReplies,
          languageCode: 'hi',
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'HOW TO UPLOAD A DOCUMENT');
    await tester.tap(find.byTooltip('Send message'));
    await tester.pumpAndSettle();

    expect(find.text('HOW TO UPLOAD A DOCUMENT'), findsOneWidget);
    expect(find.text('Reply to HOW TO UPLOAD A DOCUMENT'), findsOneWidget);
    expect(spokenReplies.spokenMessages, [
      (text: 'Reply to HOW TO UPLOAD A DOCUMENT', languageCode: 'hi'),
    ]);

    await tester.tap(find.byTooltip('Turn off voice replies'));
    await tester.pumpAndSettle();
    expect(spokenReplies.stopCount, 1);
    await tester.enterText(find.byType(TextField), 'ANOTHER QUESTION');
    await tester.tap(find.byTooltip('Send message'));
    await tester.pumpAndSettle();
    expect(find.text('Reply to ANOTHER QUESTION'), findsOneWidget);
    expect(spokenReplies.spokenMessages, hasLength(1));

    await tester.tap(find.byTooltip('Turn on voice replies'));
    await tester.enterText(find.byType(TextField), 'ONE MORE QUESTION');
    await tester.tap(find.byTooltip('Send message'));
    await tester.pumpAndSettle();
    expect(spokenReplies.spokenMessages, hasLength(2));
    expect(
      spokenReplies.spokenMessages.last.text,
      'Reply to ONE MORE QUESTION',
    );
  });
}

class _FakeChatSpeechService implements ChatSpeechService {
  final List<({String text, String languageCode})> spokenMessages = [];
  int stopCount = 0;

  @override
  Future<void> speak(String text, {required String languageCode}) async {
    spokenMessages.add((text: text, languageCode: languageCode));
  }

  @override
  Future<void> stop() async {
    stopCount++;
  }

  @override
  Future<void> dispose() async {}
}
