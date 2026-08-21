import 'package:flutter/material.dart';
import '../models/quiz_question.dart';
import '../themes/app_page_route.dart';
import 'review_screen.dart';

class ResultScreen extends StatelessWidget {
  final int score;
  final int total;
  final List<QuizQuestion> questions;
  final List<int?> selectedAnswers;

  const ResultScreen({
    super.key,
    required this.score,
    required this.total,
    required this.questions,
    required this.selectedAnswers,
  });

  @override
  Widget build(BuildContext context) {
    final percentage = ((score / total) * 100).round();

    String grade;
    String message;

    if (percentage >= 90) {
      grade = "A+";
      message = "Outstanding! 🌟";
    } else if (percentage >= 80) {
      grade = "A";
      message = "Excellent work!";
    } else if (percentage >= 70) {
      grade = "B";
      message = "Great job!";
    } else if (percentage >= 60) {
      grade = "C";
      message = "Good effort!";
    } else {
      grade = "F";
      message = "Keep practicing!";
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text("Quiz Result"),
        centerTitle: true,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Icon(
                Icons.emoji_events,
                size: 90,
                color: Colors.amber,
              ),

              const SizedBox(height: 20),

              const Text(
                "Quiz Completed!",
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 30),

              Text(
                "$score / $total",
                style: const TextStyle(
                  fontSize: 48,
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 10),

              Text(
                "$percentage%",
                style: const TextStyle(
                  fontSize: 32,
                ),
              ),

              const SizedBox(height: 10),

              Text(
                "Grade: $grade",
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 10),

              Text(
                message,
                style: const TextStyle(
                  fontSize: 18,
                ),
              ),

              const SizedBox(height: 40),

              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(
                          Icons.check_circle,
                          color: Colors.green,
                        ),
                        title: const Text("Correct Answers"),
                        trailing: Text(
                          "$score",
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                          ),
                        ),
                      ),

                      const Divider(),

                      ListTile(
                        leading: const Icon(
                          Icons.cancel,
                          color: Colors.red,
                        ),
                        title: const Text("Wrong Answers"),
                        trailing: Text(
                          "${total - score}",
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 30),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.menu_book),
                  label: const Text("Review Answers"),
                  onPressed: () {
                    Navigator.push(
                      context,
                      AppPageRoute(
                        page: ReviewScreen(
                          questions: questions,
                          selectedAnswers: selectedAnswers,
                        ),
                      ),
                    );
                  },
                ),
              ),

              const SizedBox(height: 15),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.home),
                  label: const Text("Back to Home"),
                  onPressed: () {
                    Navigator.popUntil(
                      context,
                      (route) => route.isFirst,
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}