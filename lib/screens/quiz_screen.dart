import 'package:flutter/material.dart';

import '../models/quiz_question.dart';
import '../services/learning_service.dart';
import '../themes/app_page_route.dart';
import '../themes/app_theme.dart';
import '../themes/theme_aware_state.dart';
import '../themes/theme_controller.dart';
import 'result_screen.dart';

class QuizScreen extends StatefulWidget {
  final List<QuizQuestion> questions;
  final String? documentName;

  const QuizScreen({
    super.key,
    required this.questions,
    this.documentName,
  });

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen>
    with ThemeAwareState<QuizScreen> {
  int currentQuestion = 0;
  late List<int?> selectedAnswers;
  bool savingResults = false;

  final LearningService learningService = LearningService();

  @override
  void initState() {
    super.initState();
    selectedAnswers = List.filled(widget.questions.length, null);
  }

  Future<void> submitQuiz() async {
    if (selectedAnswers.any((answer) => answer == null)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please answer all questions before submitting.'),
        ),
      );
      return;
    }

    var score = 0;
    final results = <Map<String, dynamic>>[];

    for (var i = 0; i < widget.questions.length; i++) {
      final question = widget.questions[i];
      final answer = selectedAnswers[i]!;
      final correct = answer == question.correctAnswer;
      if (correct) score++;

      results.add({
        'concept': question.concept,
        'prerequisite': question.prerequisite,
        'difficulty': question.difficulty,
        'correct': correct,
      });
    }

    setState(() => savingResults = true);

    try {
      await learningService.recordQuizResults(
        results: results,
        documentName: widget.documentName,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => savingResults = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save learning progress: $e')),
      );
      return;
    }

    if (!mounted) return;

    Navigator.pushReplacement(
      context,
      AppPageRoute(
        page: ResultScreen(
          score: score,
          total: widget.questions.length,
          questions: widget.questions,
          selectedAnswers: selectedAnswers,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final question = widget.questions[currentQuestion];
    final colors = AppColors.of(ThemeController.instance.isDark);

    return Scaffold(
      appBar: AppBar(
        title: Text('Question ${currentQuestion + 1}/${widget.questions.length}'),
        centerTitle: true,
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isPhone = constraints.maxWidth < 600;

          return Padding(
            padding: EdgeInsets.all(isPhone ? 14 : 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(
                  value: (currentQuestion + 1) / widget.questions.length,
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(8),
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Chip(
                      avatar: const Icon(Icons.psychology, size: 18),
                      label: Text(question.concept),
                    ),
                    Chip(
                      avatar: const Icon(Icons.speed, size: 18),
                      label: Text(question.difficulty.toUpperCase()),
                    ),
                  ],
                ),
                if (question.prerequisite.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Prerequisite: ${question.prerequisite}',
                    style: TextStyle(color: colors.textMuted),
                  ),
                ],
                const SizedBox(height: 18),
                Text(
                  question.question,
                  style: TextStyle(
                    fontSize: isPhone ? 20 : 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 20),
                Expanded(
                  child: ListView.builder(
                    itemCount: question.options.length,
                    itemBuilder: (context, index) {
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: RadioListTile<int>(
                          value: index,
                          groupValue: selectedAnswers[currentQuestion],
                          title: Text(question.options[index]),
                          onChanged: savingResults
                              ? null
                              : (value) {
                                  setState(() {
                                    selectedAnswers[currentQuestion] = value;
                                  });
                                },
                        ),
                      );
                    },
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        onPressed: currentQuestion == 0 || savingResults
                            ? null
                            : () => setState(() => currentQuestion--),
                        child: const Text('Previous'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: savingResults
                            ? null
                            : () {
                                if (currentQuestion == widget.questions.length - 1) {
                                  submitQuiz();
                                } else {
                                  setState(() => currentQuestion++);
                                }
                              },
                        child: savingResults
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Text(
                                currentQuestion == widget.questions.length - 1
                                    ? 'Submit Quiz'
                                    : 'Next',
                              ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
