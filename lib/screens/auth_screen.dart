import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../login_tab.dart';
import '../register_tab.dart';
import '../themes/app_theme.dart';
import '../themes/theme_aware_state.dart';
import '../themes/theme_controller.dart';
import '../widgets/app_background.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen>
    with ThemeAwareState<AuthScreen> {
  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(ThemeController.instance.isDark);

    return Scaffold(
      body: Stack(
        children: [
          const AppBackground(),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  const SizedBox(height: 40),

                  Icon(
                    Icons.school,
                    size: 76,
                    color: colors.accentSoft,
                  ),

                  const SizedBox(height: 14),

                  Text(
                    "MindMesh",
                    style: GoogleFonts.playfairDisplay(
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.2,
                      color: colors.textPrimary,
                    ),
                  ),

                  const SizedBox(height: 6),

                  Text(
                    "Study like it's a whole vibe.",
                    style: TextStyle(
                      fontSize: 14,
                      color: colors.textSecondary,
                      letterSpacing: 0.2,
                    ),
                  ),

                  const SizedBox(height: 34),

                  // Wrapped in Expanded (rather than leaving
                  // DefaultTabController as a plain, unbounded child of
                  // this Column) so the nested Column below — the one
                  // that holds the pill tab bar AND the Expanded
                  // TabBarView — actually receives a bounded height to
                  // expand within. Skipping this causes the classic
                  // "RenderFlex children have non-zero flex but
                  // incoming height constraints are unbounded" crash.
                  Expanded(
                    child: DefaultTabController(
                      length: 2,
                      child: Column(
                        children: [
                        Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: colors.cardBackground.withOpacity(0.72),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: colors.border),
                          ),
                          child: TabBar(
                            dividerColor: Colors.transparent,
                            indicatorSize: TabBarIndicatorSize.tab,
                            indicator: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  colors.accentSoft,
                                  colors.accentPrimary,
                                ],
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: colors.accentPrimary
                                      .withOpacity(0.45),
                                  blurRadius: 16,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            labelColor: colors.textPrimary,
                            unselectedLabelColor: colors.textMuted,
                            labelStyle: const TextStyle(
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.3,
                            ),
                            unselectedLabelStyle: const TextStyle(
                              fontWeight: FontWeight.w600,
                            ),
                            tabs: const [
                              Tab(text: "Login"),
                              Tab(text: "Register"),
                            ],
                          ),
                        ),

                        const SizedBox(height: 18),

                        // Same Expanded-inside-a-bounded-Column pattern
                        // the screen used before this rewrite — the
                        // Stack/Scaffold body above gives this whole
                        // tree a bounded height, so Expanded here just
                        // takes "whatever's left" instead of guessing
                        // a fixed pixel height.
                        const Expanded(
                          child: TabBarView(
                            children: [
                              LoginTab(),
                              RegisterTab(),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
