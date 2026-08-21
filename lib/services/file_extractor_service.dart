import 'dart:convert';
import 'dart:typed_data';

import 'package:syncfusion_flutter_pdf/pdf.dart';

class FileExtractorService {
  static Future<String> extractText(
    Uint8List bytes,
    String extension,
  ) async {
    switch (extension.toLowerCase()) {
      case 'pdf':
        return _extractPdf(bytes);

      case 'txt':
        return utf8.decode(bytes);

      case 'docx':
        throw Exception(
          'DOCX extraction will be added next.',
        );

      default:
        throw Exception(
          'Unsupported file type: .$extension',
        );
    }
  }

  static String _extractPdf(Uint8List bytes) {
    final document = PdfDocument(
      inputBytes: bytes,
    );

    String extractedText = '';

    for (int i = 0; i < document.pages.count; i++) {
      extractedText += PdfTextExtractor(document)
          .extractText(
        startPageIndex: i,
      );
      extractedText += '\n';
    }

    document.dispose();

    return extractedText;
  }
}