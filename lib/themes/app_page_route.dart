import 'package:flutter/material.dart';

/// MindMesh's signature screen transition: a soft upward drift,
/// gentle scale-in, and cross-fade, instead of Flutter's default
/// platform transition (which is either an abrupt cut or a generic
/// slide depending on platform). Used everywhere the app pushes a
/// new screen, so moving between Home, the Knowledge Map, Flashcards,
/// Quiz, and Profile all feel like part of the same considered
/// design instead of default framework chrome.
class AppPageRoute<T> extends PageRouteBuilder<T> {
  final Widget page;

  AppPageRoute({required this.page, super.settings})
      : super(
          transitionDuration: const Duration(milliseconds: 420),
          reverseTransitionDuration: const Duration(milliseconds: 320),
          opaque: true,
          pageBuilder: (context, animation, secondaryAnimation) => page,
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            final entrance = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic,
            );

            // The outgoing screen eases back and dims slightly, so
            // the incoming one visibly arrives "on top" of it
            // rather than the two just swapping.
            final exit = CurvedAnimation(
              parent: secondaryAnimation,
              curve: Curves.easeInOutCubic,
            );

            return FadeTransition(
              opacity: entrance,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.05),
                  end: Offset.zero,
                ).animate(entrance),
                child: ScaleTransition(
                  scale: Tween<double>(begin: 0.97, end: 1.0).animate(entrance),
                  child: FadeTransition(
                    opacity: Tween<double>(begin: 1.0, end: 0.85).animate(exit),
                    child: child,
                  ),
                ),
              ),
            );
          },
        );
}
