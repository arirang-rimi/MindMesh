import 'package:firebase_auth/firebase_auth.dart';

import 'data_proxy_service.dart';
import 'embedding_service.dart';
import 'local_storage_service.dart';

class RagService {
  final LocalStorageService _localStorage = LocalStorageService();

  // Common conversational filler that isn't useful for finding
  // relevant document text. Without filtering these out, a phrasing
  // like "I want to study for my quiz on php and mysql" would burn
  // every search slot on "want"/"study"/"quiz" before ever reaching
  // the words that actually matter ("php", "mysql") — which is
  // exactly what caused chat to say it couldn't find material that
  // had, in fact, been uploaded.
  static const Set<String> _stopWords = {
    'the', 'and', 'for', 'are', 'but', 'not', 'you', 'your', 'have',
    'has', 'had', 'want', 'wants', 'wanted', 'need', 'needs', 'needed',
    'help', 'please', 'study', 'studying', 'learn', 'learning',
    'quiz', 'quizzes', 'test', 'tests', 'exam', 'exams', 'coming',
    'this', 'that', 'these', 'those', 'about', 'with', 'from', 'know',
    'tell', 'explain', 'give', 'make', 'can', 'could', 'would',
    'should', 'will', 'shall', 'today', 'tomorrow', 'soon', 'week',
    'month', 'monday', 'tuesday', 'wednesday', 'thursday', 'friday',
    'saturday', 'sunday', 'me', 'my', 'mine', 'what', 'when', 'where',
    'why', 'how', 'who', 'more', 'some', 'any', 'all',
  };

  static const int _maxChunks = 6;

  Future<String> getContext(String question) async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) return "";

    final usedKeys = <String>{};
    final selected = <Map<String, dynamic>>[];

    // 1. Semantic ("meaning-based") search, if it's been set up.
    // This understands paraphrasing and related concepts, not just
    // literal word matches — e.g. a question about "how PHP talks
    // to a database" can match a chunk that never uses those exact
    // words. Entirely optional: if no OpenAI key has been
    // configured yet, or the SQL migration for it hasn't been run,
    // this quietly does nothing and step 2 below still works exactly
    // as it always has.
    try {
      final semanticMatches = await _semanticSearch(question, user.email!);

      for (final row in semanticMatches) {
        final key = "${row['file_name']}#${row['chunk_number']}";
        if (usedKeys.contains(key)) continue;
        usedKeys.add(key);
        selected.add(row);
      }
    } catch (e) {
      print("Semantic search unavailable, using keyword search: $e");
    }

    // 2. Keyword search (cloud + local), used to fill any remaining
    // slots and as the sole source when semantic search isn't set
    // up.
    if (selected.length < _maxChunks) {
      final keywordMatches = await _keywordSearch(question, user);

      for (final row in keywordMatches) {
        if (selected.length >= _maxChunks) break;

        final key = "${row['file_name']}#${row['chunk_number']}";
        if (usedKeys.contains(key)) continue;
        usedKeys.add(key);
        selected.add(row);
      }
    }

    if (selected.isEmpty) {
      return "";
    }

    final buffer = StringBuffer();

    for (final match in selected) {
      buffer.writeln(
        "[${match["file_name"]}, chunk ${match["chunk_number"]}]",
      );
      buffer.writeln(match["content"]);
      buffer.writeln();
    }

    // Final safety limit.
    const int maxContextCharacters = 12000;

    String context = buffer.toString();

    if (context.length > maxContextCharacters) {
      context = context.substring(0, maxContextCharacters);
    }

    return context;
  }

  Future<List<Map<String, dynamic>>> _semanticSearch(
    String question,
    String ownerEmail,
  ) async {
    final embeddings = await EmbeddingService.embed([question]);

    if (embeddings.isEmpty) return [];

    final response = await DataProxyService.matchDocuments(
      queryEmbedding: embeddings.first,
      matchCount: _maxChunks,
    );

    return response.map((raw) {
      final row = Map<String, dynamic>.from(raw);
      return {
        "content": row["content"]?.toString() ?? "",
        "file_name": row["file_name"]?.toString() ?? "",
        "chunk_number": row["chunk_number"]?.toString() ?? "",
      };
    }).toList();
  }

  Future<List<Map<String, dynamic>>> _keywordSearch(
    String question,
    User user,
  ) async {
    // Extract useful words from the question.
    final rawWords = question
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .map((word) => word.replaceAll(RegExp(r'[^a-z0-9]'), ''))
        .where((word) => word.length > 2)
        .toSet()
        .toList();

    if (rawWords.isEmpty) {
      return [];
    }

    // Drop filler words so real keywords aren't crowded out of the
    // top slots below. If filtering removes everything (a question
    // made entirely of filler), fall back to the unfiltered list
    // rather than searching with nothing.
    final meaningfulWords =
        rawWords.where((word) => !_stopWords.contains(word)).toList();

    final words = meaningfulWords.isNotEmpty ? meaningfulWords : rawWords;

    // We only search using the most useful words.
    final searchWords = words.take(8).toList();

    final candidates = <Map<String, dynamic>>[];

    // Search the cloud "documents" table (the normal, fully synced
    // case). Matches ANY of the search words — the server builds
    // that OR filter itself, scoped to the caller's verified owner
    // email.
    try {
      final response = await DataProxyService.keywordSearchDocuments(
        searchWords,
      );

      candidates.addAll(response);
    } catch (e) {
      print("Supabase RAG search error: $e");
      // Don't give up yet — the local cache below still lets chat
      // work while offline or unreachable.
    }

    // Also search the local cache. This matters because a document
    // can sit in local cache for a little while before it finishes
    // syncing to the cloud (e.g. uploaded moments ago, or while
    // offline) — Summarize/Flashcards/Quiz already read from this
    // same local cache, so chat should be able to "see" the same
    // documents instead of saying it can't find them.
    try {
      final localDocs = await _localStorage.loadDocuments();

      final seen = candidates
          .map((c) => "${c['file_name']}#${c['chunk_number']}")
          .toSet();

      for (final row in localDocs) {
        final rowOwner = row['owner_email']?.toString();
        if (rowOwner != null && rowOwner != user.email) {
          continue;
        }

        final key = "${row['file_name']}#${row['chunk_number']}";
        if (seen.contains(key)) continue;
        seen.add(key);

        candidates.add(row);
      }
    } catch (e) {
      print("Local RAG search error: $e");
    }

    if (candidates.isEmpty) {
      return [];
    }

    // Rank chunks by how many of the question's words they contain.
    // (Cloud rows are pre-filtered by the ilike query above, but
    // local rows above were added unconditionally, so score > 0 is
    // what actually filters those down to relevant ones.)
    final matches = candidates
        .map((raw) {
          final row = Map<String, dynamic>.from(raw);
          final content = row["content"]?.toString() ?? "";
          final lowerContent = content.toLowerCase();

          final score = searchWords
              .where((word) => lowerContent.contains(word))
              .length;

          return {
            "content": content,
            "file_name": row["file_name"]?.toString() ?? "",
            "chunk_number": row["chunk_number"]?.toString() ?? "",
            "score": score,
          };
        })
        .where((m) => (m["score"] as int) > 0)
        .toList();

    matches.sort(
      (a, b) => (b["score"] as int).compareTo(a["score"] as int),
    );

    return matches.take(_maxChunks).toList();
  }
}
