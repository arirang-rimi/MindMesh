import 'groq_proxy.dart';
import 'text_sampler.dart';

class SummaryService {
  static const String _model = 'openai/gpt-oss-20b';

  Future<String> summarize(String text) async {
    // Keep input comfortably below the TPM limit, but sample across
    // the whole document instead of just its opening section.
    final safeText = TextSampler.sample(text, maxChars: 5000);

    const systemPrompt = '''
You are MindMesh, an AI study assistant.

Summarize the supplied study material into useful
study notes.

RULES:

- Use ONLY the supplied material.
- Do not add outside information.
- Preserve important definitions.
- Preserve important relationships between concepts.
- Use clear headings.
- Use concise bullet points.
- Keep the summary useful for exam preparation.
- Do not invent facts.
- Do not mention that you are an AI.
- Do not use markdown code blocks.
''';

    final userPrompt = '''
Create concise study notes from this material:

--- STUDY MATERIAL ---

$safeText

--- END STUDY MATERIAL ---
''';

    try {
      final data = await GroqProxy.chat(
        model: _model,
        messages: [
          {'role': 'system', 'content': systemPrompt},
          {'role': 'user', 'content': userPrompt},
        ],
        temperature: 0.2,
        maxTokens: 1400,
      );

      final content = data['choices']?[0]?['message']?['content'];

      if (content == null || content.toString().trim().isEmpty) {
        throw Exception('Groq returned an empty summary.');
      }

      return content.toString().trim();
    } catch (e) {
      throw Exception('Failed to generate summary: $e');
    }
  }
}
