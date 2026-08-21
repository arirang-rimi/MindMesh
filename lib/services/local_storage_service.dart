import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class LocalStorageService {
  static const String _documentsKey = 'mindmesh_documents';

  Future<void> saveDocuments(
    List<Map<String, dynamic>> documents,
  ) async {
    final prefs = await SharedPreferences.getInstance();

    final jsonString = jsonEncode(documents);

    await prefs.setString(
      _documentsKey,
      jsonString,
    );
  }

  Future<List<Map<String, dynamic>>> loadDocuments() async {
    final prefs = await SharedPreferences.getInstance();

    final jsonString = prefs.getString(_documentsKey);

    if (jsonString == null || jsonString.isEmpty) {
      return [];
    }

    try {
      final decoded = jsonDecode(jsonString);

      if (decoded is! List) {
        return [];
      }

      return decoded
          .whereType<Map>()
          .map(
            (item) => Map<String, dynamic>.from(item),
          )
          .toList();
    } catch (e) {
      print('Local document cache error: $e');
      return [];
    }
  }

  Future<void> clearDocuments() async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.remove(_documentsKey);
  }
}