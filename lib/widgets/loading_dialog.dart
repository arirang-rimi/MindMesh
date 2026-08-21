import 'package:flutter/material.dart';

import '../themes/app_theme.dart';
import '../themes/theme_controller.dart';
import 'app_dialog.dart';

/// Shows a small non-dismissible modal with a spinner + message,
/// used while the AI is generating a summary, quiz, or flashcards
/// so the app doesn't look frozen during the wait (Groq generation
/// can take several seconds). Pops in with the same blur + overshoot
/// scale as every other MindMesh dialog instead of a flat fade.
Future<void> showLoadingDialog(BuildContext context, String message) {
  final colors = AppColors.of(ThemeController.instance.isDark);

  return showAppDialog<void>(
    context,
    barrierDismissible: false,
    builder: (dialogContext) {
      return PopScope(
        canPop: false,
        child: AlertDialog(
          backgroundColor: colors.cardBackground,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: colors.border),
          ),
          content: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
              const SizedBox(width: 18),
              Flexible(
                child: Text(
                  message,
                  style: TextStyle(color: colors.textPrimary),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Closes a dialog previously opened with [showLoadingDialog].
/// Safe to call even if no dialog is currently showing.
void hideLoadingDialog(BuildContext context) {
  final navigator = Navigator.of(context, rootNavigator: true);
  if (navigator.canPop()) {
    navigator.pop();
  }
}
