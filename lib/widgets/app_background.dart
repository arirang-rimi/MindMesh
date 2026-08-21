import 'package:flutter/material.dart';

import '../themes/theme_controller.dart';

/// The moody "dark academia library" backdrop used behind several
/// screens (Home, Profile, Knowledge Map, Auth).
///
/// In dark mode this is the library photo — candlelit leaded-glass
/// bookcases — with a graduated scrim over it (darker at the top and
/// bottom where text sits, lighter through the middle) so the photo
/// stays genuinely visible instead of reading as "plain black with a
/// picture buried under it." In light mode the photo is dropped in
/// favor of a plain parchment background, since a dark, moody photo
/// doesn't read well behind light-mode text.
///
/// Usage: put this as the first child of a Stack, in place of the
/// old pair of Positioned.fill widgets (image + overlay).
class AppBackground extends StatelessWidget {
  const AppBackground({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = ThemeController.instance.isDark;

    return Positioned.fill(
      child: isDark
          ? Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(
                  'assets/images/dark_academia_library.jpeg',
                  fit: BoxFit.cover,
                  alignment: const Alignment(0, -0.35),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0.0, 0.42, 1.0],
                      colors: [
                        Colors.black.withOpacity(0.58),
                        Colors.black.withOpacity(0.42),
                        Colors.black.withOpacity(0.80),
                      ],
                    ),
                  ),
                ),
              ],
            )
          : Container(color: const Color(0xFFF4ECDD)),
    );
  }
}
