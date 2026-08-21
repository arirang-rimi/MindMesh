class ChunkService {
  static List<String> splitText(
    String text, {
    int chunkSize = 800,
  }) {
    final words = text.split(' ');

    List<String> chunks = [];

    for (int i = 0; i < words.length; i += chunkSize) {
      final end =
          (i + chunkSize < words.length) ? i + chunkSize : words.length;

      chunks.add(words.sublist(i, end).join(' '));
    }

    return chunks;
  }
}