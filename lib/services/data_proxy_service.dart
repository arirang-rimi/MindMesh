import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

/// Thrown when the `data-proxy` Supabase Edge Function can't be
/// reached, rejects the caller, or returns an error.
class DataProxyException implements Exception {
  final String message;
  DataProxyException(this.message);

  @override
  String toString() => message;
}

/// Talks to the `data-proxy` Supabase Edge Function instead of
/// calling `supabase.from(...)` / `supabase.storage` / `supabase.rpc`
/// directly from the app.
///
/// Why this exists: the app signs users in through Firebase, not
/// Supabase Auth, so every request used to carry the exact same
/// public Supabase anon key with no way for Supabase's Row Level
/// Security to tell one user's requests from another's. That meant
/// the app was simply trusting whatever `owner_email` it sent —
/// anyone with their browser's dev tools open could read or write
/// any other user's documents, quiz history, or knowledge-map data.
///
/// `data-proxy` (see supabase/functions/data-proxy) fixes this: it
/// verifies the caller's Firebase ID token itself, then performs the
/// requested operation server-side using the *verified* email/uid —
/// never one the client supplied. This service is the only thing in
/// the app that's still allowed to know about that function; every
/// screen/service that used to touch `documents`, `concept_schedule`,
/// `learning_progress`, or the `pdfs` storage bucket directly now
/// goes through here instead. (`supabase/sql/lockdown_setup.sql` is
/// what actually blocks the old direct-access path.)
class DataProxyService {
  static const _base =
      'https://jlewykqvktuaiemkggmd.supabase.co/functions/v1/data-proxy';

  // Supabase's public anon key — same one already in lib/main.dart.
  // Not a secret; every Supabase project ships this in the client.
  static const _anonKey = 'sb_publishable_Xvm6xu4yUxBhdgbawCtL5A_E0C2tzYJ';

  static Future<String> _idToken() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw DataProxyException('Not signed in.');
    }
    final token = await user.getIdToken();
    if (token == null || token.isEmpty) {
      throw DataProxyException(
        'Could not get a login token — try signing out and back in.',
      );
    }
    return token;
  }

  static dynamic _decode(http.Response res) {
    dynamic data;
    try {
      data = res.body.isEmpty ? null : jsonDecode(res.body);
    } catch (_) {
      data = null;
    }

    if (res.statusCode != 200) {
      final message = (data is Map && data['error'] != null)
          ? data['error'].toString()
          : 'Server error (${res.statusCode}).';
      throw DataProxyException(message);
    }

    return data;
  }

  static Future<dynamic> _call(
    String action,
    Map<String, dynamic> body,
  ) async {
    final idToken = await _idToken();
    final http.Response res;
    try {
      res = await http.post(
        Uri.parse('$_base?action=$action'),
        headers: {
          'apikey': _anonKey,
          'Authorization': 'Bearer $idToken',
          'Content-Type': 'application/json',
        },
        body: jsonEncode(body),
      );
    } catch (e) {
      throw DataProxyException('Could not reach the server: $e');
    }
    return _decode(res);
  }

  static List<Map<String, dynamic>> _asMapList(dynamic data) {
    if (data is! List) return [];
    return data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  // ------------------------------------------------------------
  // documents
  // ------------------------------------------------------------

  static Future<List<Map<String, dynamic>>> listDocuments() async {
    return _asMapList(await _call('list_documents', {}));
  }

  static Future<List<Map<String, dynamic>>> insertDocuments(
    List<Map<String, dynamic>> rows,
  ) async {
    return _asMapList(await _call('insert_documents', {'rows': rows}));
  }

  static Future<void> deleteDocumentsByFileId(String fileId) async {
    await _call('delete_documents_by_file_id', {'fileId': fileId});
  }

  static Future<void> deleteDocumentById(int id) async {
    await _call('delete_document_by_id', {'id': id});
  }

  static Future<List<Map<String, dynamic>>> keywordSearchDocuments(
    List<String> words,
  ) async {
    return _asMapList(
      await _call('keyword_search_documents', {'words': words}),
    );
  }

  static Future<List<Map<String, dynamic>>> matchDocuments({
    required List<double> queryEmbedding,
    int matchCount = 6,
  }) async {
    return _asMapList(
      await _call('match_documents', {
        'queryEmbedding': queryEmbedding,
        'matchCount': matchCount,
      }),
    );
  }

  static Future<List<Map<String, dynamic>>> pendingEmbeddings() async {
    return _asMapList(await _call('pending_embeddings', {}));
  }

  static Future<void> updateEmbedding({
    required int id,
    required List<double> embedding,
  }) async {
    await _call('update_embedding', {'id': id, 'embedding': embedding});
  }

  // ------------------------------------------------------------
  // storage (pdfs bucket)
  // ------------------------------------------------------------

  static Future<String> uploadDocumentFile({
    required String fileName,
    required String contentType,
    required Uint8List bytes,
  }) async {
    final idToken = await _idToken();
    final uri = Uri.parse(
      '$_base?action=upload_document_file'
      '&fileName=${Uri.encodeQueryComponent(fileName)}'
      '&contentType=${Uri.encodeQueryComponent(contentType)}',
    );

    final http.Response res;
    try {
      res = await http.post(
        uri,
        headers: {
          'apikey': _anonKey,
          'Authorization': 'Bearer $idToken',
          // The function reads this as the raw request body, not JSON.
          'Content-Type': contentType,
        },
        body: bytes,
      );
    } catch (e) {
      throw DataProxyException('Could not reach the server: $e');
    }

    final data = _decode(res);
    if (data is Map && data['storagePath'] != null) {
      return data['storagePath'].toString();
    }
    throw DataProxyException('Upload succeeded but no storage path was returned.');
  }

  static Future<String> getSignedUrl(String storagePath) async {
    final data = await _call('get_signed_url', {'storagePath': storagePath});
    if (data is Map && data['signedUrl'] != null) {
      return data['signedUrl'].toString();
    }
    throw DataProxyException('No signed URL was returned.');
  }

  // ------------------------------------------------------------
  // concept_schedule
  // ------------------------------------------------------------

  static Future<Map<String, dynamic>?> getConceptScheduleOne(
    String concept,
  ) async {
    final data = await _call('get_concept_schedule_one', {
      'concept': concept,
    });
    if (data == null) return null;
    return Map<String, dynamic>.from(data as Map);
  }

  static Future<void> upsertConceptSchedule(
    Map<String, dynamic> row,
  ) async {
    await _call('upsert_concept_schedule', {'row': row});
  }

  static Future<List<Map<String, dynamic>>> listConceptSchedule() async {
    return _asMapList(await _call('list_concept_schedule', {}));
  }

  // ------------------------------------------------------------
  // learning_progress
  // ------------------------------------------------------------

  static Future<void> insertLearningProgress(
    List<Map<String, dynamic>> rows,
  ) async {
    await _call('insert_learning_progress', {'rows': rows});
  }

  static Future<List<Map<String, dynamic>>> listLearningProgress({
    String? documentName,
  }) async {
    return _asMapList(
      await _call('list_learning_progress', {
        if (documentName != null) 'documentName': documentName,
      }),
    );
  }
}
