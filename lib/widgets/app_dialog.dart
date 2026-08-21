import 'dart:ui';

import 'package:flutter/material.dart';

/// A replacement for Flutter's plain `showDialog` with a more
/// tactile entrance: the backdrop blurs in, and the dialog itself
/// scales up with a slight overshoot ("pops") instead of just
/// fading in place. Used everywhere MindMesh shows a modal — the
/// loading spinner, confirmation dialogs — so those moments feel
/// considered rather than like stock Material dialogs.
Future<T?> showAppDialog<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black.withOpacity(0.58),
    transitionDuration: const Duration(milliseconds: 320),
    pageBuilder: (context, animation, secondaryAnimation) {
      return builder(context);
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final scaleCurve = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeIn,
      );

      final fadeCurve = CurvedAnimation(
        parent: animation,
        curve: const Interval(0, 0.6, curve: Curves.easeOut),
        reverseCurve: Curves.easeIn,
      );

      return BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: 4 * animation.value,
          sigmaY: 4 * animation.value,
        ),
        child: FadeTransition(
          opacity: fadeCurve,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.88, end: 1.0).animate(scaleCurve),
            child: child,
          ),
        ),
      );
    },
  );
}
