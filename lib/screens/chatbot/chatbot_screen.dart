import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../services/api/api_service.dart';
import '../../services/chat_speech_service.dart';
import '../../services/chatbot_service.dart';
import '../../widgets/common/chatbot_overlay.dart';
import '../../widgets/common/dms_app_bar.dart';

class ChatbotScreen extends StatefulWidget {
  const ChatbotScreen({
    super.key,
    this.chatbotService,
    this.speechService,
    this.languageCode = 'en',
  });

  final ChatbotService? chatbotService;
  final ChatSpeechService? speechService;
  final String languageCode;

  @override
  State<ChatbotScreen> createState() => _ChatbotScreenState();
}

class _ChatbotScreenState extends State<ChatbotScreen> {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  final List<_ChatMessage> _messages = [
    const _ChatMessage(
      text: 'Hi! Ask me anything about using DMS.',
      isUser: false,
    ),
  ];
  late final ChatbotService _chatbotService;
  late final bool _ownsChatbotService;
  late final ChatSpeechService _speechService;
  late final bool _ownsSpeechService;
  String? _error;
  String? _speechError;
  String? _failedMessage;
  bool _isSending = false;
  bool _isVoiceEnabled = true;

  @override
  void initState() {
    super.initState();
    ChatbotOverlayController.enterChatScreen();
    _ownsChatbotService = widget.chatbotService == null;
    _chatbotService = widget.chatbotService ?? ChatbotService();
    _ownsSpeechService = widget.speechService == null;
    _speechService = widget.speechService ?? FlutterTtsChatSpeechService();
  }

  @override
  void dispose() {
    ChatbotOverlayController.leaveChatScreen();
    if (_ownsChatbotService) _chatbotService.close();
    if (_ownsSpeechService) unawaited(_speechService.dispose());
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage([String? retryMessage]) async {
    final message = (retryMessage ?? _messageController.text).trim();
    if (message.isEmpty || _isSending) return;

    setState(() {
      if (retryMessage == null) {
        _messages.add(_ChatMessage(text: message, isUser: true));
      }
      _isSending = true;
      _error = null;
    });
    if (retryMessage == null) _messageController.clear();
    _scrollToBottom();

    try {
      final reply = await _chatbotService.sendMessage(message);
      if (!mounted) return;
      setState(() {
        _messages.add(_ChatMessage(text: reply, isUser: false));
        _failedMessage = null;
        _speechError = null;
      });
      if (_isVoiceEnabled) unawaited(_speakReply(reply));
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _failedMessage = message;
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
        _scrollToBottom();
      }
    }
  }

  Future<void> _speakReply(String reply) async {
    try {
      await _speechService.speak(reply, languageCode: widget.languageCode);
    } on Exception catch (error) {
      if (mounted && _isVoiceEnabled) {
        setState(() => _speechError = 'Could not read the reply aloud: $error');
      }
    }
  }

  Future<void> _toggleVoice() async {
    final enabled = !_isVoiceEnabled;
    setState(() {
      _isVoiceEnabled = enabled;
      _speechError = null;
    });
    if (!enabled) {
      try {
        await _speechService.stop();
      } on Exception catch (error) {
        if (mounted) {
          setState(() => _speechError = 'Could not stop speech: $error');
        }
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: DmsAppBar(
        title: 'DMS Assistant',
        actions: [
          IconButton(
            tooltip: _isVoiceEnabled
                ? 'Turn off voice replies'
                : 'Turn on voice replies',
            onPressed: _toggleVoice,
            icon: Icon(
              _isVoiceEnabled
                  ? Icons.volume_up_outlined
                  : Icons.volume_off_outlined,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.all(12),
                itemCount: _messages.length + (_isSending ? 1 : 0),
                itemBuilder: (context, index) {
                  if (index == _messages.length) {
                    return const _TypingIndicator();
                  }
                  return _MessageBubble(message: _messages[index]);
                },
              ),
            ),
            if (_error != null)
              Material(
                color: colors.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _error!,
                          style: TextStyle(color: colors.onErrorContainer),
                        ),
                      ),
                      TextButton(
                        onPressed: _isSending || _failedMessage == null
                            ? null
                            : () => _sendMessage(_failedMessage),
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),
            if (_speechError != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _speechError!,
                    style: TextStyle(color: colors.error),
                  ),
                ),
              ),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
              decoration: BoxDecoration(
                color: colors.surface,
                border: Border(top: BorderSide(color: colors.outlineVariant)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _messageController,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _sendMessage(),
                      decoration: InputDecoration(
                        hintText: 'Ask a question...',
                        filled: true,
                        fillColor: colors.surfaceContainerHighest,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 12,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: 'Send message',
                    onPressed: _isSending ? null : () => _sendMessage(),
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(48, 48),
                    ),
                    icon: _isSending
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatMessage {
  const _ChatMessage({required this.text, required this.isUser});

  final String text;
  final bool isUser;
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message});

  final _ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final background = message.isUser
        ? AppColors.primary
        : colors.surfaceContainerHighest;
    final foreground = message.isUser ? Colors.white : colors.onSurface;
    return Align(
      alignment: message.isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Semantics(
        label: message.isUser
            ? 'You: ${message.text}'
            : 'DMS Assistant: ${message.text}',
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.78,
          ),
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(18),
          ),
          child: SelectableText(
            message.text,
            style: TextStyle(color: foreground),
          ),
        ),
      ),
    );
  }
}

class _TypingIndicator extends StatelessWidget {
  const _TypingIndicator();

  @override
  Widget build(BuildContext context) => const Align(
    alignment: Alignment.centerLeft,
    child: Padding(
      padding: EdgeInsets.only(bottom: 12),
      child: SizedBox(
        width: 52,
        height: 40,
        child: Card(
          child: Center(
            child: SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        ),
      ),
    ),
  );
}
