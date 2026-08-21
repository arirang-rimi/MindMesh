import 'package:flutter/widgets.dart';

import 'theme_controller.dart';

/// Mix this into any State that reads `AppColors.of(...)` directly
/// (rather than through `Theme.of(context)`) so the screen rebuilds
/// itself the moment the user toggles Settings > Appearance — even
/// when this screen sits further down the navigation stack than
/// the one the toggle was tapped from, which otherwise wouldn't
/// pick up the change until it rebuilds for some unrelated reason.
mixin ThemeAwareState<T extends StatefulWidget> on State<T> {
  @override
  void initState() {
    super.initState();
    ThemeController.instance.addListener(_onThemeChanged);
  }

  @override
  void dispose() {
    ThemeController.instance.removeListener(_onThemeChanged);
    super.dispose();
  }

  void _onThemeChanged() {
    if (mounted) setState(() {});
  }
}
