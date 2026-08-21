/// Produces a representative sample of a long document instead of
/// just keeping its first N characters.
///
/// Quiz/flashcard/summary generation sends documents to Groq with a
/// character budget (to stay under Groq's tokens-per-minute limit).
/// Simply truncating at the budget means anything past the first
/// couple of pages — often the bulk of the real content, since the
/// first pages are commonly a title page, table of contents, or
/// introduction — never reaches the model. Sampling evenly across
/// the whole document gives the model visibility into the entire
/// source instead of just the opening section.
class TextSampler {
  static String sample(String text, {int maxChars = 5000}) {
    final trimmed = text.trim();

    if (trimmed.length <= maxChars) {
      return trimmed;
    }

    const int segments = 5;
    final int perSegment = maxChars ~/ segments;
    final int segmentStride = trimmed.length ~/ segments;

    final buffer = StringBuffer();

    for (int i = 0; i < segments; i++) {
      final start = i * segmentStride;

      if (start >= trimmed.length) break;

      final end = (start + perSegment > trimmed.length)
          ? trimmed.length
          : start + perSegment;

      buffer.writeln(trimmed.substring(start, end));
      buffer.writeln();
    }

    var result = buffer.toString().trim();

    if (result.length > maxChars) {
      result = result.substring(0, maxChars);
    }

    return result;
  }
}
