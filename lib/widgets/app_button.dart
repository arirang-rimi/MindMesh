import 'package:flutter/material.dart';

import '../themes/app_theme.dart';
import '../themes/theme_aware_state.dart';
import '../themes/theme_controller.dart';

/// Which "role" an [AppButton] plays, which decides its coloring.
enum AppButtonVariant { primary, danger, outline }

/// MindMesh's hero button: a subtle gradient fill instead of a flat
/// color, a soft colored glow instead of a plain drop shadow, and a
/// tactile press animation (it visibly settles into the page when
/// tapped, then springs back). Meant for the handful of buttons that
/// matter most on a screen — Login, Ask MindMesh, Upload — not for
/// every incidental tap target.
class AppButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool isLoading;
  final AppButtonVariant variant;
  final double? width;

  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    this.variant = AppButtonVariant.primary,
    this.width,
  });

  @override
  State<AppButton> createState() => _AppButtonState();
}

class _AppButtonState extends State<AppButton>
    with SingleTickerProviderStateMixin, ThemeAwareState<AppButton> {
  late final AnimationController _pressController;
  bool _pressed = false;
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    _pressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 140),
    );
  }

  @override
  void dispose() {
    _pressController.dispose();
    super.dispose();
  }

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
    if (value) {
      _pressController.forward();
    } else {
      _pressController.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(ThemeController.instance.isDark);
    final disabled = widget.onPressed == null || widget.isLoading;

    Color base;
    Color glow;

    switch (widget.variant) {
      case AppButtonVariant.primary:
        base = colors.accentPrimary;
        glow = colors.accentSoft;
        break;
      case AppButtonVariant.danger:
        base = colors.danger;
        glow = colors.danger;
        break;
      case AppButtonVariant.outline:
        base = colors.cardBackground;
        glow = colors.accentSoft;
        break;
    }

    final isOutline = widget.variant == AppButtonVariant.outline;
    final foreground = isOutline ? colors.textPrimary : Colors.white;

    final gradientColors = isOutline
        ? [colors.cardBackground, colors.cardBackground]
        : [
            Color.lerp(base, Colors.white, 0.10)!,
            base,
            Color.lerp(base, Colors.black, 0.20)!,
          ];

    // Hovering lifts the button and blooms its glow — pressing it
    // settles it back down. Together they read as one continuous
    // "this is alive" gesture rather than two separate effects.
    final hovering = !disabled && _hovered;
    final hoverLift = (hovering && !_pressed) ? -3.0 : 0.0;

    return MouseRegion(
      cursor: disabled ? MouseCursor.defer : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTapDown: disabled ? null : (_) => _setPressed(true),
        onTapUp: disabled ? null : (_) => _setPressed(false),
        onTapCancel: disabled ? null : () => _setPressed(false),
        onTap: disabled ? null : widget.onPressed,
        child: AnimatedBuilder(
          animation: _pressController,
          builder: (context, child) {
            final scale = 1.0 - (_pressController.value * 0.035);
            return Transform.scale(scale: scale, child: child);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            width: widget.width,
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 26),
            transform: Matrix4.translationValues(0, hoverLift, 0),
            transformAlignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: gradientColors,
              ),
              borderRadius: BorderRadius.circular(16),
              border: isOutline
                  ? Border.all(
                      color: hovering
                          ? colors.accentSoft.withOpacity(0.85)
                          : colors.border,
                      width: 1.4,
                    )
                  : null,
              boxShadow: disabled
                  ? const []
                  : [
                      BoxShadow(
                        color: glow.withOpacity(
                          _pressed ? 0.16 : (hovering ? 0.42 : 0.32),
                        ),
                        blurRadius: _pressed ? 8 : (hovering ? 24 : 18),
                        spreadRadius: _pressed ? 0 : (hovering ? 2 : 1),
                        offset: Offset(0, _pressed ? 2 : (hovering ? 8 : 6)),
                      ),
                    ],
            ),
            child: Opacity(
            opacity: disabled && !widget.isLoading ? 0.5 : 1.0,
            child: Row(
              mainAxisSize:
                  widget.width == null ? MainAxisSize.min : MainAxisSize.max,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (widget.isLoading) ...[
                  SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      valueColor: AlwaysStoppedAnimation(foreground),
                    ),
                  ),
                  const SizedBox(width: 12),
                ] else if (widget.icon != null) ...[
                  Icon(widget.icon, size: 19, color: foreground),
                  const SizedBox(width: 10),
                ],
                Flexible(
                  child: Text(
                    widget.label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.5,
                      color: foreground,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }
}
