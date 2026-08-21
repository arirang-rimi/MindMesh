class QuizQuestion {
  final String question;
  final List<String> options;
  final int correctAnswer;
  final String concept;
  final String difficulty;
  final String prerequisite;

  QuizQuestion({
    required this.question,
    required this.options,
    required this.correctAnswer,
    this.concept = 'General',
    this.difficulty = 'medium',
    this.prerequisite = '',
  });

  factory QuizQuestion.fromJson(Map<String, dynamic> json) {
    final rawOptions = json['options'];
    final rawCorrect = json['correctAnswer'];

    return QuizQuestion(
      question: json['question']?.toString() ?? '',
      options: rawOptions is List
          ? rawOptions.map((e) => e.toString()).toList()
          : const [],
      correctAnswer: rawCorrect is int
          ? rawCorrect
          : int.tryParse(rawCorrect?.toString() ?? '') ?? 0,
      concept: _clean(json['concept'], fallback: 'General'),
      difficulty: _clean(json['difficulty'], fallback: 'medium').toLowerCase(),
      prerequisite: _clean(json['prerequisite']),
    );
  }

  static String _clean(dynamic value, {String fallback = ''}) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? fallback : text;
  }

  Map<String, dynamic> toJson() {
    return {
      'question': question,
      'options': options,
      'correctAnswer': correctAnswer,
      'concept': concept,
      'difficulty': difficulty,
      'prerequisite': prerequisite,
    };
  }
}
