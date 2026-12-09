import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';

class ChatbotOverlayConfig {
  const ChatbotOverlayConfig({
    required this.onOpen,
    required this.isVisible,
    required this.onVisibilityChanged,
  });

  final VoidCallback onOpen;
  final bool isVisible;
  final ValueChanged<bool> onVisibilityChanged;
}

class ChatbotOverlayController {
  ChatbotOverlayController._();

  static final configuration = ValueNotifier<ChatbotOverlayConfig?>(null);
  static final isChatScreenOpen = ValueNotifier<bool>(false);
  static int _openChatScreens = 0;

  static void enterChatScreen() {
    _openChatScreens++;
    isChatScreenOpen.value = _openChatScreens > 0;
  }

  static void leaveChatScreen() {
    if (_openChatScreens > 0) _openChatScreens--;
    isChatScreenOpen.value = _openChatScreens > 0;
  }
}

class ChatbotOverlayHost extends StatefulWidget {
  const ChatbotOverlayHost({super.key, required this.child});

  final Widget child;

  @override
  State<ChatbotOverlayHost> createState() => _ChatbotOverlayHostState();
}

class _ChatbotOverlayHostState extends State<ChatbotOverlayHost> {
  Offset? _position;

  Offset _boundPosition(Offset position, BoxConstraints constraints) {
    final maxX = (constraints.maxWidth - 72).clamp(0.0, double.infinity);
    final maxY = (constraints.maxHeight - 72).clamp(0.0, double.infinity);
    return Offset(
      position.dx.clamp(0.0, maxX).toDouble(),
      position.dy.clamp(0.0, maxY).toDouble(),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => ValueListenableBuilder<bool>(
      valueListenable: ChatbotOverlayController.isChatScreenOpen,
      builder: (context, isChatScreenOpen, _) =>
          ValueListenableBuilder<ChatbotOverlayConfig?>(
            valueListenable: ChatbotOverlayController.configuration,
            builder: (context, config, _) => Stack(
              fit: StackFit.expand,
              children: [
                widget.child,
                if (!isChatScreenOpen && config != null && config.isVisible)
                  _buildButton(context, constraints, config),
              ],
            ),
          ),
    ),
  );

  Widget _buildButton(
    BuildContext context,
    BoxConstraints constraints,
    ChatbotOverlayConfig config,
  ) {
    final maxY = (constraints.maxHeight - 72).clamp(0.0, double.infinity);
    final defaultLeft = constraints.maxWidth - 72 - 16;
    final defaultTop =
        constraints.maxHeight - MediaQuery.paddingOf(context).bottom - 144;
    final position = _boundPosition(
      _position ??
          Offset(
            defaultLeft.clamp(0.0, double.infinity).toDouble(),
            defaultTop.clamp(0.0, maxY).toDouble(),
          ),
      constraints,
    );
    return Positioned(
      left: position.dx,
      top: position.dy,
      child: Semantics(
        key: const ValueKey('floating-chat-button'),
        label: 'Talk to ARI',
        button: true,
        child: GestureDetector(
          onPanUpdate: (details) {
            setState(() {
              _position = _boundPosition(position + details.delta, constraints);
            });
          },
          child: SizedBox(
            width: 72,
            height: 72,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  bottom: 0,
                  child: Material(
                    color: AppColors.primary,
                    elevation: 6,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: config.onOpen,
                      child: const SizedBox(
                        width: 60,
                        height: 60,
                        child: Icon(
                          Icons.support_agent_rounded,
                          color: Colors.white,
                          size: 30,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
