import 'package:flutter/material.dart';

import '../services/learning_service.dart';
import '../services/quiz_service.dart';
import '../services/rag_service.dart';
import '../themes/app_page_route.dart';
import '../themes/app_theme.dart';
import '../themes/theme_aware_state.dart';
import '../themes/theme_controller.dart';
import '../widgets/app_background.dart';
import '../widgets/loading_dialog.dart';
import '../widgets/top_nav.dart';
import 'profile_screen.dart';
import 'quiz_screen.dart';

class LearningMapScreen extends StatefulWidget {
  const LearningMapScreen({super.key});

  @override
  State<LearningMapScreen> createState() => _LearningMapScreenState();
}

class _LearningMapScreenState extends State<LearningMapScreen>
    with ThemeAwareState<LearningMapScreen> {
  final LearningService learningService = LearningService();
  final QuizService quizService = QuizService();
  final RagService ragService = RagService();

  List<LearningConcept> concepts = [];
  List<ConceptSchedule> dueConcepts = [];
  bool loading = true;
  String? reviewingConcept;

  @override
  void initState() {
    super.initState();
    loadMap();
  }

  Future<void> loadMap() async {
    setState(() => loading = true);
    try {
      final result = await learningService.getKnowledgeState();
      final due = await learningService.getDueConcepts();
      if (!mounted) return;
      setState(() {
        concepts = result;
        dueConcepts = due;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not load learning map: $e')),
      );
    }
  }

  Future<void> reviewConcept(ConceptSchedule due) async {
    if (reviewingConcept != null) return;

    setState(() => reviewingConcept = due.concept);
    showLoadingDialog(context, 'Building your review for "${due.concept}"...');

    try {
      final context0 = await ragService.getContext(due.concept);

      if (context0.trim().isEmpty) {
        if (!mounted) return;
        hideLoadingDialog(context);
        setState(() => reviewingConcept = null);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Could not find material about "${due.concept}" to build a '
              'review from. It may be from a document that was removed.',
            ),
          ),
        );
        return;
      }

      final questions = await quizService.generateFocusedQuiz(
        context0,
        concept: due.concept,
        documentName: due.documentName,
      );

      if (!mounted) return;
      hideLoadingDialog(context);
      setState(() => reviewingConcept = null);

      await Navigator.push(
        context,
        AppPageRoute(
          page: QuizScreen(
            questions: questions,
            documentName: due.documentName.isEmpty ? null : due.documentName,
          ),
        ),
      );

      // The concept's schedule may have just changed — refresh.
      loadMap();
    } catch (e) {
      if (!mounted) return;
      hideLoadingDialog(context);
      setState(() => reviewingConcept = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not build review: $e')),
      );
    }
  }

  Color statusColor(LearningConcept concept) {
    if (concept.stability >= 0.80) return Colors.green;
    if (concept.stability >= 0.60) return Colors.amber;
    if (concept.stability >= 0.40) return Colors.orange;
    return Colors.redAccent;
  }

  @override
  Widget build(BuildContext context) {
    final overall = learningService.overallStability(concepts);
    final priority = learningService.getPriorityConcept(concepts);
    final colors = AppColors.of(ThemeController.instance.isDark);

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
        title: const Text('🧠 Knowledge Map'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: loadMap),
          SizedBox(
            width: 230,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: TopNav(
                  active: TopNavItem.knowledgeMap,
                  onHomeTap: () => Navigator.pop(context),
                  onKnowledgeMapTap: () {},
                  onProfileTap: () {
                    Navigator.push(
                      context,
                      AppPageRoute(page: const ProfileScreen()),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          const AppBackground(),
          if (loading)
            const Center(child: CircularProgressIndicator())
          else if (concepts.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Text(
                  'Your Knowledge Map is waiting.\n\nComplete an adaptive quiz and MindMesh will build your learner profile.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 20,
                    height: 1.5,
                  ),
                ),
              ),
            )
          else
            RefreshIndicator(
              onRefresh: loadMap,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(18),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 950),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _overviewCard(colors, overall),
                        const SizedBox(height: 16),
                        if (dueConcepts.isNotEmpty) _dueForReviewCard(colors),
                        if (dueConcepts.isNotEmpty) const SizedBox(height: 16),
                        if (priority != null) _priorityCard(colors, priority),
                        const SizedBox(height: 16),
                        _learningPathCard(colors),
                        const SizedBox(height: 16),
                        Text(
                          'Concept Stability',
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 10),
                        ...concepts.map(
                          (c) => _conceptCard(colors, c, statusColor(c)),
                        ),
                        const SizedBox(height: 18),
                        Card(
                          color: colors.cardBackground.withOpacity(0.95),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              'MindMesh uses a transparent project heuristic: 55% demonstrated accuracy + 25% recency + 20% repeated evidence. Older performance gradually loses weight. Prerequisite relationships are used when selecting the next focus.',
                              style: TextStyle(
                                color: colors.textMuted,
                                height: 1.5,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _overviewCard(AppColors colors, double overall) {
    final percent = (overall * 100).round();
    return Card(
      color: colors.cardBackground.withOpacity(0.96),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'OVERALL KNOWLEDGE STABILITY',
              style: TextStyle(
                color: colors.textSecondary,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '$percent%',
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 34,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            LinearProgressIndicator(value: overall, minHeight: 10),
            const SizedBox(height: 10),
            Text(
              '${concepts.fold<int>(0, (sum, c) => sum + c.attempts)} assessment records across ${concepts.length} concepts.',
              style: TextStyle(color: colors.textMuted),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dueForReviewCard(AppColors colors) {
    return Card(
      color: colors.successCard.withOpacity(0.96),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '📅 DUE FOR REVIEW',
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.successAccent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${dueConcepts.length}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Spaced repetition: these concepts are scheduled for '
              'review now, based on how you\'ve done on them before.',
              style: TextStyle(color: colors.textMuted),
            ),
            const SizedBox(height: 12),
            ...dueConcepts.map((due) {
              final isBusy = reviewingConcept == due.concept;
              final overdueLabel = due.daysOverdue > 0
                  ? '${due.daysOverdue}d overdue'
                  : 'Due today';

              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            due.concept,
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            overdueLabel,
                            style: TextStyle(
                              color: colors.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    ElevatedButton(
                      onPressed: (reviewingConcept != null)
                          ? null
                          : () => reviewConcept(due),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: colors.successAccent,
                        foregroundColor: Colors.white,
                      ),
                      child: isBusy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Review Now'),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _priorityCard(AppColors colors, LearningConcept concept) {
    final difficulty = learningService.adaptiveDifficulty(concept);
    return Card(
      color: colors.highlightCard.withOpacity(0.96),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '🎯 RECOMMENDED FOCUS',
              style: TextStyle(
                color: colors.textPrimary,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              concept.name,
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 25,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${(concept.stability * 100).round()}% stability • ${concept.status}',
              style: TextStyle(color: colors.textSecondary),
            ),
            const SizedBox(height: 8),
            Text(
              'Next quiz difficulty: ${difficulty.toUpperCase()}',
              style: TextStyle(color: colors.textPrimary),
            ),
            if (concept.prerequisite.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Prerequisite relationship: ${concept.prerequisite} → ${concept.name}',
                style: TextStyle(color: colors.textMuted),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _learningPathCard(AppColors colors) {
    final edges = concepts
        .where((c) => c.prerequisite.isNotEmpty)
        .toList();

    return Card(
      color: colors.cardBackground.withOpacity(0.96),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '🔗 LEARNING PATH',
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            if (edges.isEmpty)
              Text(
                'No prerequisite relationships have been detected yet.',
                style: TextStyle(color: colors.textMuted),
              )
            else
              ...edges.map(
                (c) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          c.prerequisite,
                          style: TextStyle(color: colors.textSecondary),
                        ),
                      ),
                      const Icon(Icons.arrow_forward, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          c.name,
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _conceptCard(AppColors colors, LearningConcept concept, Color color) {
    return Card(
      color: colors.cardBackground.withOpacity(0.94),
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              children: [
                Text(concept.emoji, style: const TextStyle(fontSize: 20)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    concept.name,
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Text(
                  '${(concept.stability * 100).round()}%',
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.bold,
                    fontSize: 17,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: concept.stability,
              minHeight: 8,
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${concept.correct}/${concept.attempts} correct',
                    style: TextStyle(color: colors.textMuted),
                  ),
                ),
                Text(concept.status, style: TextStyle(color: color)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
