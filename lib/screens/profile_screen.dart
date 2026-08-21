import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/data_proxy_service.dart';
import '../services/embedding_service.dart';
import '../services/local_storage_service.dart';
import '../themes/app_page_route.dart';
import '../themes/app_theme.dart';
import '../themes/theme_aware_state.dart';
import '../themes/theme_controller.dart';
import '../widgets/app_background.dart';
import '../widgets/app_button.dart';
import '../widgets/app_dialog.dart';
import '../widgets/top_nav.dart';
import 'auth_screen.dart';
import 'learning_map_screen.dart';

class ProfileScreen extends StatefulWidget {
  final int documentCount;

  // Optional (defaults to 0) so screens that don't track a live
  // document count — like the knowledge map's nav pill — can still
  // push here without needing to plumb that number through.
  const ProfileScreen({super.key, this.documentCount = 0});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with ThemeAwareState<ProfileScreen> {
  final LocalStorageService localStorage = LocalStorageService();
  bool clearingCache = false;
  bool backfillingEmbeddings = false;
  String? backfillStatus;

  Future<void> _backfillEmbeddings() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user?.email == null) return;

    setState(() {
      backfillingEmbeddings = true;
      backfillStatus = 'Checking for documents that need updating...';
    });

    try {
      final pending = await DataProxyService.pendingEmbeddings();

      if (pending.isEmpty) {
        if (!mounted) return;
        setState(() {
          backfillingEmbeddings = false;
          backfillStatus = 'Everything is already up to date.';
        });
        return;
      }

      const batchSize = 20;
      var done = 0;

      for (var i = 0; i < pending.length; i += batchSize) {
        final batch = pending.sublist(
          i,
          i + batchSize > pending.length ? pending.length : i + batchSize,
        );

        final embeddings = await EmbeddingService.embed(
          batch.map((r) => r['content'].toString()).toList(),
        );

        for (var j = 0; j < batch.length; j++) {
          if (j >= embeddings.length) continue;
          await DataProxyService.updateEmbedding(
            id: (batch[j]['id'] as num).toInt(),
            embedding: embeddings[j],
          );
        }

        done += batch.length;

        if (!mounted) return;
        setState(() {
          backfillStatus = 'Updated $done of ${pending.length} chunks...';
        });
      }

      if (!mounted) return;
      setState(() {
        backfillingEmbeddings = false;
        backfillStatus = 'Done — $done chunks now support smart search.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        backfillingEmbeddings = false;
        backfillStatus =
            "Couldn't update yet — this needs the OpenAI setup step "
            'from the README (API key + SQL migration). ($e)';
      });
    }
  }

  Future<void> _confirmClearCache() async {
    final colors = AppColors.of(ThemeController.instance.isDark);

    final confirmed = await showAppDialog<bool>(
      context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: colors.cardBackground,
        title: Text(
          'Clear local cache?',
          style: TextStyle(color: colors.textPrimary),
        ),
        content: Text(
          'This removes documents cached on this device for offline use. '
          'Anything already synced to the cloud is not affected and will '
          'reload the next time you\'re online.',
          style: TextStyle(color: colors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              'Clear',
              style: TextStyle(color: colors.danger),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => clearingCache = true);

    try {
      await localStorage.clearDocuments();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Local cache cleared.')),
        );
      }
    } finally {
      if (mounted) setState(() => clearingCache = false);
    }
  }

  Future<void> _signOut() async {
    await FirebaseAuth.instance.signOut();

    if (!mounted) return;

    Navigator.pushAndRemoveUntil(
      context,
      AppPageRoute(page: const AuthScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final isDark = ThemeController.instance.isDark;
    final colors = AppColors.of(isDark);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: colors.cardBackground.withOpacity(0.92),
        elevation: 0,
        centerTitle: false,
        titleSpacing: 18,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(18)),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: colors.border),
        ),
        title: const Text('Profile & Settings'),
        actions: [
          SizedBox(
            width: 230,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: TopNav(
                  active: TopNavItem.profile,
                  onHomeTap: () => Navigator.pop(context),
                  onKnowledgeMapTap: () {
                    Navigator.push(
                      context,
                      AppPageRoute(page: const LearningMapScreen()),
                    );
                  },
                  onProfileTap: () {},
                ),
              ),
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          const AppBackground(),
          SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 20),
                    Container(
                      width: 84,
                      height: 84,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [colors.accentSoft, colors.accentPrimary],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: colors.accentPrimary.withOpacity(0.45),
                            blurRadius: 18,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Icon(
                        Icons.person,
                        size: 42,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      user?.email ?? 'Not signed in',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 17,
                        color: colors.textPrimary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 28),
                    _sectionCard(
                      colors: colors,
                      title: 'Appearance',
                      children: [
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          secondary: Icon(
                            isDark ? Icons.dark_mode : Icons.light_mode,
                            color: colors.textSecondary,
                          ),
                          title: Text(
                            'Dark mode',
                            style: TextStyle(color: colors.textPrimary),
                          ),
                          subtitle: Text(
                            isDark
                                ? 'The original moody library look.'
                                : 'A lighter, parchment-style look.',
                            style: TextStyle(color: colors.textMuted),
                          ),
                          value: isDark,
                          onChanged: (value) =>
                              ThemeController.instance.setDark(value),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _sectionCard(
                      colors: colors,
                      title: 'Study materials',
                      children: [
                        _statRow(
                          colors: colors,
                          icon: Icons.menu_book_rounded,
                          label: 'Documents uploaded',
                          value: '${widget.documentCount}',
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _sectionCard(
                      colors: colors,
                      title: 'Storage',
                      children: [
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            Icons.cleaning_services_outlined,
                            color: colors.textSecondary,
                          ),
                          title: Text(
                            'Clear local cache',
                            style: TextStyle(color: colors.textPrimary),
                          ),
                          subtitle: Text(
                            'Frees space on this device only.',
                            style: TextStyle(color: colors.textMuted),
                          ),
                          trailing: clearingCache
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Icon(
                                  Icons.chevron_right,
                                  color: colors.textMuted,
                                ),
                          onTap: clearingCache ? null : _confirmClearCache,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _sectionCard(
                      colors: colors,
                      title: 'Smart search',
                      children: [
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            Icons.travel_explore,
                            color: colors.textSecondary,
                          ),
                          title: Text(
                            'Update older documents',
                            style: TextStyle(color: colors.textPrimary),
                          ),
                          subtitle: Text(
                            'Lets chat find meaning, not just exact words, '
                            'in documents uploaded before this feature. '
                            'Requires the OpenAI setup step in the README.',
                            style: TextStyle(color: colors.textMuted),
                          ),
                          trailing: backfillingEmbeddings
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Icon(
                                  Icons.chevron_right,
                                  color: colors.textMuted,
                                ),
                          onTap: backfillingEmbeddings
                              ? null
                              : _backfillEmbeddings,
                        ),
                        if (backfillStatus != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            backfillStatus!,
                            style: TextStyle(
                              color: colors.accentSoft,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 16),
                    _sectionCard(
                      colors: colors,
                      title: 'About',
                      children: [
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            Icons.info_outline,
                            color: colors.textSecondary,
                          ),
                          title: Text(
                            'MindMesh',
                            style: TextStyle(color: colors.textPrimary),
                          ),
                          subtitle: Text(
                            'Version 1.0.0',
                            style: TextStyle(color: colors.textMuted),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 28),
                    AppButton(
                      label: 'Sign out',
                      icon: Icons.logout,
                      variant: AppButtonVariant.danger,
                      width: double.infinity,
                      onPressed: _signOut,
                    ),
                    const SizedBox(height: 30),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionCard({
    required AppColors colors,
    required String title,
    required List<Widget> children,
  }) {
    return Card(
      color: colors.cardBackground.withOpacity(0.94),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title.toUpperCase(),
              style: TextStyle(
                color: colors.textSecondary,
                fontWeight: FontWeight.bold,
                fontSize: 13,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _statRow({
    required AppColors colors,
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, color: colors.accentSoft, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: colors.textPrimary),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: colors.textSecondary,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}
