import 'dart:convert';

import '../models/flashcard.dart';
import 'groq_proxy.dart';
import 'text_sampler.dart';

class FlashcardService {
  static const String _model = 'openai/gpt-oss-20b';

  Future<List<Flashcard>> generateFlashcards(String text) async {
    // Keep the request small enough for the TPM limit, but sample
    // across the whole document instead of just its opening section.
    final safeText = TextSampler.sample(text, maxChars: 5000);

    // Try twice. Sometimes the model returns fewer cards than requested.
    for (int attempt = 1; attempt <= 2; attempt++) {
      try {
        final cards = await _generateAttempt(
          text: safeText,
          attempt: attempt,
        );

        if (cards.length == 12) {
          return cards;
        }

        print(
          'Attempt $attempt produced ${cards.length}/12 cards.',
        );
      } catch (e) {
        print(
          'Flashcard attempt $attempt failed: $e',
        );

        if (attempt == 2) {
          rethrow;
        }
      }
    }

    throw Exception(
      'Could not generate 12 flashcards. Please try again.',
    );
  }

  Future<List<Flashcard>> _generateAttempt({
    required String text,
    required int attempt,
  }) async {
    final systemPrompt = '''
You are MindMesh, an AI study assistant.

Generate EXACTLY 12 flashcards from the supplied study material.

Your response MUST be one valid JSON object:

{
  "flashcards": [
    {
      "front": "short question",
      "back": "short answer",
      "concept": "topic"
    }
  ]
}

ABSOLUTE REQUIREMENTS:

- There MUST be exactly 12 objects inside "flashcards".
- Every object MUST have "front", "back", and "concept".
- Never omit any field.
- Never use null values.
- Do not duplicate cards.
- Use ONLY information from the supplied material.
- Do not use outside knowledge.
- Keep each front short.
- Keep each back short, preferably 1-2 sentences.
- Keep each concept short.
- Return ONLY JSON.
- No markdown.
- No ```json.
- No explanation before or after the JSON.

IMPORTANT:
Count the cards before responding.
The final JSON MUST contain 12 flashcards.
''';

    final userPrompt = '''
Create exactly 12 flashcards from this study material.

Study material:

$text

This is generation attempt $attempt.

REMEMBER:
Return exactly 12 flashcards.
Each card MUST contain:
front
back
concept
''';

    final data = await GroqProxy.chat(
      model: _model,
      messages: [
        {'role': 'system', 'content': systemPrompt},
        {'role': 'user', 'content': userPrompt},
      ],
      temperature: 0.1,
      maxTokens: 1800,
      responseFormat: {'type': 'json_object'},
    );

    final content = data['choices']?[0]?['message']?['content'];

    if (content == null || content.toString().trim().isEmpty) {
      throw Exception('Groq returned an empty response.');
    }

    return _parseCards(content.toString());
  }

  List<Flashcard> _parseCards(String response) {
    String cleaned = response.trim();

    // Remove markdown fences if present.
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

    // Try extracting JSON if the model added extra text.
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
      return [];
    }

    dynamic flashcardsData;

    if (decoded['flashcards'] is List) {
      flashcardsData = decoded['flashcards'];
    } else if (decoded['cards'] is List) {
      flashcardsData = decoded['cards'];
    } else if (decoded['data'] is List) {
      flashcardsData = decoded['data'];
    }

    if (flashcardsData is! List) {
      return [];
    }

    final cards = <Flashcard>[];

    for (final item in flashcardsData) {
      if (item is! Map) {
        continue;
      }

      // Accept our expected names.
      String front = item['front']?.toString().trim() ?? '';
      String back = item['back']?.toString().trim() ?? '';
      String concept = item['concept']?.toString().trim() ?? '';

      // Also accept common alternative names.
      if (front.isEmpty) {
        front = item['question']?.toString().trim() ?? '';
      }

      if (front.isEmpty) {
        front = item['term']?.toString().trim() ?? '';
      }

      if (back.isEmpty) {
        back = item['answer']?.toString().trim() ?? '';
      }

      if (back.isEmpty) {
        back = item['explanation']?.toString().trim() ?? '';
      }

      if (concept.isEmpty) {
        concept = item['topic']?.toString().trim() ?? '';
      }

      if (concept.isEmpty) {
        concept = item['subject']?.toString().trim() ?? '';
      }

      // If the model omitted concept but produced a valid
      // question and answer, don't throw away the card.
      if (concept.isEmpty && front.isNotEmpty && back.isNotEmpty) {
        concept = 'Key Concept';
      }

      if (front.isEmpty || back.isEmpty) {
        continue;
      }

      cards.add(Flashcard(front: front, back: back, concept: concept));

      if (cards.length == 12) {
        break;
      }
    }

    return cards;
  }
}
