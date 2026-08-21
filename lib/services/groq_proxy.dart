import 'package:supabase_flutter/supabase_flutter.dart';

/// Thrown when the `groq-proxy` Supabase Edge Function can't be
/// reached, or returns something other than a successful response.
class GroqProxyException implements Exception {
  final String message;

  GroqProxyException(this.message);

  @override
  String toString() => message;
}

/// Talks to Groq through a Supabase Edge Function instead of calling
/// api.groq.com directly from the app.
///
/// The Groq API key used to live in the bundled `.env` file, which
/// meant it shipped inside every compiled build (APK/IPA/web) and
/// could be pulled out by anyone. It now lives only as a secret on
/// the `groq-proxy` Edge Function (see supabase/functions/groq-proxy),
/// so the client never sees it.
class GroqProxy {
  static final SupabaseClient _client = Supabase.instance.client;

  static Future<Map<String, dynamic>> chat({
    required String model,
    required List<Map<String, String>> messages,
    double temperature = 0.2,
    int maxTokens = 1024,
    Map<String, String>? responseFormat,
  }) async {
    final FunctionResponse response;

    try {
      response = await _client.functions.invoke(
        'groq-proxy',
        body: {
          'model': model,
          'messages': messages,
          'temperature': temperature,
          'max_tokens': maxTokens,
          if (responseFormat != null) 'response_format': responseFormat,
        },
      );
    } catch (e) {
      throw GroqProxyException('Could not reach the AI service: $e');
    }

    final data = response.data;

    if (response.status != 200) {
      throw GroqProxyException(
        'AI service error (${response.status}): $data',
      );
    }

    if (data is Map<String, dynamic>) {
      return data;
    }

    if (data is Map) {
      return Map<String, dynamic>.from(data);
    }

    throw GroqProxyException('Unexpected response from AI service.');
  }
}
