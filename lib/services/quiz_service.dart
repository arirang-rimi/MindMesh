import 'dart:convert';

import '../models/quiz_question.dart';
import 'groq_proxy.dart';
import 'learning_service.dart';
import 'text_sampler.dart';

class QuizService {
  static const String _model = 'openai/gpt-oss-20b';

  final LearningService _learning = LearningService();

  Future<List<QuizQuestion>> generateQuiz(
    String text, {
    String? documentName,
  }) async {
    // Keep the request safely below the Groq TPM limit, but sample
    // across the whole document instead of just its opening section.
    final safeText = TextSampler.sample(text, maxChars: 5000);

    final concepts = await _learning.getKnowledgeState(
      documentName: documentName,
    );

    final priority = _learning.getPriorityConcept(concepts);

    final difficulty = _learning.adaptiveDifficulty(priority);

    final adaptiveInstruction = priority == null
        ? '''
This is the first assessment for this material.

Identify several important concepts from the supplied
material and distribute the 10 questions across them.
'''
        : '''
This is an adaptive follow-up assessment.

The weakest concept is "${priority.name}"
with ${(priority.stability * 100).round()}% stability.

At least 5 questions should focus on that concept
or its direct supporting concepts.

Target difficulty: $difficulty.
''';

    final systemPrompt = '''
You are MindMesh, an AI study assistant.

Generate exactly 10 multiple-choice questions from
the supplied study material.

RETURN ONLY ONE VALID JSON OBJECT.

The JSON MUST have this structure:

{
  "questions": [
    {
      "question": "question text",
      "options": [
        "actual answer choice 1",
        "actual answer choice 2",
        "actual answer choice 3",
        "actual answer choice 4"
      ],
      "correctAnswer": 0,
      "concept": "specific concept",
      "difficulty": "easy",
      "prerequisite": ""
    }
  ]
}

STRICT RULES:

1. Exactly 10 question objects.
2. Every question has exactly 4 options.
3. Options MUST be real answer choices.
4. NEVER use A, B, C, D as options.
5. correctAnswer MUST be 0, 1, 2, or 3.
6. Every concept must actually appear in the material.
7. Do not invent facts.
8. Do not use outside knowledge.
9. difficulty must be exactly:
   easy, medium, or hard.
10. prerequisite must be a concept from the material
    or an empty string.
11. Questions should test understanding.
12. Distractors must be plausible but incorrect.
13. Do not duplicate questions.
14. Do not use General, Unknown, Miscellaneous,
    or Study Material as a concept.
15. Return ONLY JSON.
16. No markdown.
17. No ```json.
18. No explanation outside the JSON.

IMPORTANT:
Before responding, count the questions.
There MUST be exactly 10.
''';

    final userPrompt = '''
$adaptiveInstruction

STUDY MATERIAL:

$safeText
''';

    try {
      final data = await GroqProxy.chat(
        model: _model,
        messages: [
          {'role': 'system', 'content': systemPrompt},
          {'role': 'user', 'content': userPrompt},
        ],
        temperature: 0.1,
        maxTokens: 2400,
        responseFormat: {'type': 'json_object'},
      );

      final content = data['choices']?[0]?['message']?['content'];

      if (content == null || content.toString().trim().isEmpty) {
        throw Exception('Groq returned an empty quiz response.');
      }

      return _parseQuiz(content.toString());
    } catch (e) {
      print('QUIZ ERROR: $e');

      throw Exception('Failed to generate quiz: $e');
    }
  }

  /// A short (5-question) quiz focused entirely on one concept, used
  /// for spaced-repetition review sessions from the Knowledge Map
  /// instead of a full 10-question quiz.
  Future<List<QuizQuestion>> generateFocusedQuiz(
    String text, {
    required String concept,
    String? documentName,
  }) async {
    final safeText = TextSampler.sample(text, maxChars: 5000);

    final systemPrompt = '''
You are MindMesh, an AI study assistant running a spaced-repetition
review session.

Generate exactly 5 multiple-choice questions from the supplied study
material, ALL focused specifically on the concept: "$concept".

RETURN ONLY ONE VALID JSON OBJECT.

The JSON MUST have this structure:

{
  "questions": [
    {
      "question": "question text",
      "options": [
        "actual answer choice 1",
        "actual answer choice 2",
        "actual answer choice 3",
        "actual answer choice 4"
      ],
      "correctAnswer": 0,
      "concept": "$concept",
      "difficulty": "medium",
      "prerequisite": ""
    }
  ]
}

STRICT RULES:

1. Exactly 5 question objects.
2. Every question has exactly 4 options.
3. Options MUST be real answer choices.
4. NEVER use A, B, C, D as options.
5. correctAnswer MUST be 0, 1, 2, or 3.
6. Every question must be about "$concept" specifically.
7. Do not invent facts.
8. Do not use outside knowledge.
9. difficulty must be exactly: easy, medium, or hard.
10. "concept" must be exactly "$concept" for every question.
11. Questions should test understanding, not memorization of wording.
12. Distractors must be plausible but incorrect.
13. Do not duplicate questions.
14. Return ONLY JSON.
15. No markdown.
16. No ```json.
17. No explanation outside the JSON.

IMPORTANT:
Before responding, count the questions.
There MUST be exactly 5.
''';

    final userPrompt = '''
STUDY MATERIAL (may cover more than just "$concept" — only use the
parts relevant to it):

$safeText
''';

    try {
      final data = await GroqProxy.chat(
        model: _model,
        messages: [
          {'role': 'system', 'content': systemPrompt},
          {'role': 'user', 'content': userPrompt},
        ],
        temperature: 0.1,
        maxTokens: 1400,
        responseFormat: {'type': 'json_object'},
      );

      final content = data['choices']?[0]?['message']?['content'];

      if (content == null || content.toString().trim().isEmpty) {
        throw Exception('Groq returned an empty review quiz response.');
      }

      return _parseQuiz(content.toString(), expectedCount: 5);
    } catch (e) {
      print('FOCUSED QUIZ ERROR: $e');

      throw Exception('Failed to generate review quiz: $e');
    }
  }

  List<QuizQuestion> _parseQuiz(String response, {int expectedCount = 10}) {
    String cleaned = response.trim();

    cleaned = cleaned.replaceAll(
      RegExp(r'^```json\s*', caseSensitive: false),
      '',
    );

    cleaned = cleaned.replaceAll(
      RegExp(r'^```\s*', caseSensitive: false),
      '',
    );

    cleaned = cleaned.replaceAll(
      RegExp(r'\s*```$', caseSensitive: false),
      '',
    );

    cleaned = cleaned.trim();

    dynamic decoded;

    try {
      decoded = jsonDecode(cleaned);
    } catch (_) {
      decoded = null;
    }

    if (decoded == null) {
      final start = cleaned.indexOf('{');
      final end = cleaned.lastIndexOf('}');

      if (start >= 0 && end > start) {
        try {
          decoded = jsonDecode(cleaned.substring(start, end + 1));
        } catch (_) {
          decoded = null;
        }
      }
    }

    if (decoded is! Map) {
      throw const FormatException('Quiz response is not valid JSON.');
    }

    dynamic questionsData;

    if (decoded['questions'] is List) {
      questionsData = decoded['questions'];
    } else if (decoded['quiz'] is List) {
      questionsData = decoded['quiz'];
    } else if (decoded['data'] is List) {
      questionsData = decoded['data'];
    }

    if (questionsData is! List) {
      throw const FormatException(
        'Quiz JSON does not contain a questions list.',
      );
    }

    final questions = <QuizQuestion>[];

    for (final item in questionsData) {
      if (item is! Map) {
        continue;
      }

      try {
        final map = Map<String, dynamic>.from(item);

        final question = QuizQuestion.fromJson(map);

        final validQuestion =
            question.question.trim().isNotEmpty &&
            question.options.length == 4 &&
            question.options.every((option) => option.trim().isNotEmpty) &&
            question.options.toSet().length == 4 &&
            question.correctAnswer >= 0 &&
            question.correctAnswer <= 3 &&
            !(
              question.options[0].trim().toUpperCase() == 'A' &&
              question.options[1].trim().toUpperCase() == 'B' &&
              question.options[2].trim().toUpperCase() == 'C' &&
              question.options[3].trim().toUpperCase() == 'D'
            );

        if (validQuestion) {
          questions.add(question);
        }
      } catch (e) {
        print('Skipping invalid quiz question: $e');
      }

      if (questions.length == expectedCount) {
        break;
      }
    }

    if (questions.length != expectedCount) {
      throw FormatException(
        'AI returned ${questions.length} valid questions '
        'instead of $expectedCount.',
      );
    }

    return questions;
  }
}
