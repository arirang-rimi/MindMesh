import 'package:flutter/material.dart';
import '../models/chat_message.dart';
import '../themes/app_theme.dart';
import '../themes/theme_controller.dart';

class ChatBubble extends StatelessWidget {
  final ChatMessage message;

  const ChatBubble({
    super.key,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(ThemeController.instance.isDark);

    return Align(
      alignment: message.isUser
          ? Alignment.centerRight
          : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.all(14),
        constraints: const BoxConstraints(maxWidth: 700),
        decoration: BoxDecoration(
          color: message.isUser
              ? Colors.deepPurple
              : colors.cardBackground,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          message.text,
          style: TextStyle(
            color: message.isUser ? Colors.white : colors.textPrimary,
            fontSize: 16,
          ),
        ),
      ),
    );
  }
}