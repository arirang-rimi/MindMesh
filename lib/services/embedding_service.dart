import 'package:supabase_flutter/supabase_flutter.dart';

/// Thrown when the embedding proxy can't be reached or returns an
/// error. Callers should treat this as "semantic search isn't set
/// up yet" and fall back to keyword search rather than surfacing
/// this to the user directly.
class EmbeddingException implements Exception {
  final String message;
  EmbeddingException(this.message);

  @override
  String toString() => message;
}

/// Talks to the `openai-embed` Supabase Edge Function to turn text
/// into vector embeddings for semantic ("meaning-based") search.
/// This is entirely optional — every caller of this service is
/// expected to catch [EmbeddingException] and fall back to
/// something else (see RagService), so the app keeps working
/// exactly as before until an OpenAI API key has been configured.
class EmbeddingService {
  static Future<List<List<double>>> embed(List<String> texts) async {
    if (texts.isEmpty) return [];

    final FunctionResponse response;

    try {
      response = await Supabase.instance.client.functions.invoke(
        'openai-embed',
        body: {'input': texts},
      );
    } catch (e) {
      throw EmbeddingException('Could not reach the embedding service: $e');
    }

    final data = response.data;

    if (response.status != 200) {
      throw EmbeddingException(
        'Embedding service error (${response.status}): $data',
      );
    }

    final items = (data is Map ? data['data'] : null);

    if (items is! List) {
      throw EmbeddingException('Embedding service returned no data.');
    }

    return items.map<List<double>>((item) {
      final embedding = (item as Map)['embedding'] as List;
      return embedding.map((v) => (v as num).toDouble()).toList();
    }).toList();
  }
}
