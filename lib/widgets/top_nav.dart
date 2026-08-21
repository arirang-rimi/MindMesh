import 'package:flutter/material.dart';

import '../themes/app_theme.dart';
import '../themes/theme_controller.dart';

/// Which of the three main screens is currently showing — decides
/// which pill in [TopNav] is highlighted.
enum TopNavItem { home, knowledgeMap, profile }

/// The pill-shaped navigation bar used at the top of Home, Knowledge
/// Map, and Profile — Home/Knowledge Map/Profile side by side in a
/// rounded pill container, with the current screen highlighted by a
/// maroon-to-rose gradient chip. Each screen passes in which item is
/// "active" plus what tapping the other two should do (usually pop
/// back to Home, or push the other screen).
class TopNav extends StatelessWidget {
  final TopNavItem active;
  final VoidCallback onHomeTap;
  final VoidCallback onKnowledgeMapTap;
  final VoidCallback onProfileTap;

  const TopNav({
    super.key,
    required this.active,
    required this.onHomeTap,
    required this.onKnowledgeMapTap,
    required this.onProfileTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(ThemeController.instance.isDark);

    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: colors.cardBackground.withOpacity(0.72),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _NavPill(
            label: "Home",
            isActive: active == TopNavItem.home,
            onTap: onHomeTap,
          ),
          _NavPill(
            label: "Knowledge Map",
            isActive: active == TopNavItem.knowledgeMap,
            onTap: onKnowledgeMapTap,
          ),
          _NavPill(
            label: "Profile",
            isActive: active == TopNavItem.profile,
            onTap: onProfileTap,
          ),
        ],
      ),
    );
  }
}

/// A single pill in [TopNav]. Split out as its own StatefulWidget
/// (rather than a plain builder function) purely so its hover flag
/// survives — a hover flag living in a local variable inside
/// TopNav's stateless build() would reset on every rebuild.
class _NavPill extends StatefulWidget {
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  const _NavPill({
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  @override
  State<_NavPill> createState() => _NavPillState();
}

class _NavPillState extends State<_NavPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(ThemeController.instance.isDark);
    final isActive = widget.isActive;
    final hovering = !isActive && _hovered;

    return MouseRegion(
      cursor: isActive ? MouseCursor.defer : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: isActive ? null : widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          transform: Matrix4.translationValues(0, hovering ? -2.0 : 0.0, 0),
          transformAlignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            color: hovering ? colors.cardBackground.withOpacity(0.9) : null,
            gradient: isActive
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [colors.accentSoft, colors.accentPrimary],
                  )
                : null,
            border: hovering
                ? Border.all(color: colors.accentSoft.withOpacity(0.6))
                : null,
            boxShadow: isActive
                ? [
                    BoxShadow(
                      color: colors.accentPrimary.withOpacity(0.45),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : hovering
                    ? [
                        BoxShadow(
                          color: colors.accentSoft.withOpacity(0.35),
                          blurRadius: 12,
                          offset: const Offset(0, 3),
                        ),
                      ]
                    : null,
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13.5,
              letterSpacing: 0.3,
              color: isActive || hovering ? colors.textPrimary : colors.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}
