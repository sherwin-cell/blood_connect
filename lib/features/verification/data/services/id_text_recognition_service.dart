import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// Reads the printed text on an ID photo on-device (ML Kit, Latin script).
///
/// The text is used only for the quick profile-to-ID check in the app; it is
/// never uploaded or stored.
class IdTextRecognitionService {
  TextRecognizer? _recognizer;

  TextRecognizer get _reader =>
      _recognizer ??= TextRecognizer(script: TextRecognitionScript.latin);

  /// Returns the recognised text lines of [image], top to bottom.
  Future<List<String>> readLines(File image) async {
    final result = await _reader.processImage(InputImage.fromFile(image));
    return [
      for (final block in result.blocks)
        for (final line in block.lines)
          if (line.text.trim().isNotEmpty) line.text.trim(),
    ];
  }

  Future<void> dispose() async {
    await _recognizer?.close();
    _recognizer = null;
  }
}
