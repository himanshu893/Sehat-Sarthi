import 'dart:convert';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

class OcrService {
  final TextRecognizer _textRecognizer = TextRecognizer();

  Future<String> processImage(String path) async {
    final inputImage = InputImage.fromFilePath(path);
    final RecognizedText recognizedText = await _textRecognizer.processImage(inputImage);
    
    // 1. "Physical Layout" Preservation (Crucial)
    // We need to force Line-by-Line reading. 
    // MLKit blocks can be column-wise. We will collect all lines and sort them.
    List<TextLine> allLines = [];
    for (var block in recognizedText.blocks) {
      allLines.addAll(block.lines);
    }

    // Sort lines by vertical position (top to bottom)
    // If y-coordinates are very close (e.g. within 10-20 pixels), we consider them the same "row".
    allLines.sort((a, b) {
      final diff = a.boundingBox.top - b.boundingBox.top;
      if (diff.abs() < 20) { // Threshold for "same line"
        return a.boundingBox.left.compareTo(b.boundingBox.left); // Sort left-to-right within a row
      }
      return diff.compareTo(0);
    });

    // Group into rows
    List<List<TextLine>> rows = [];
    if (allLines.isNotEmpty) {
      rows.add([allLines[0]]);
      for (int i = 1; i < allLines.length; i++) {
        final current = allLines[i];
        final prev = rows.last.last;
        
        // Check if current line is roughly on the same vertical level as the previous one in this row
        // Using center Y or top Y comparison
        final verticalDiff = (current.boundingBox.top - prev.boundingBox.top).abs();
        
        if (verticalDiff < 20) {
          rows.last.add(current);
        } else {
          rows.add([current]);
        }
      }
    }

    List<String> finalLines = [];

    for (var row in rows) {
      // Sort items in row left to right
      row.sort((a, b) => a.boundingBox.left.compareTo(b.boundingBox.left));

      String rowText = row.map((line) => line.text).join(" "); // Add space between columns

      // 3. Artifact Cleaning (Regex)
      String cleaned = _cleanArtifacts(rowText);
      
      if (cleaned.isNotEmpty) {
        finalLines.add(cleaned);
      }
    }

    // 4. The Final Output Format (Physical Layout String)
    return finalLines.join("\n");
  }

  String _cleanArtifacts(String text) {
    // Standardize whitespace: multiple spaces -> single space
    String cleaned = text.replaceAll(RegExp(r'\s+'), ' ');

    // Remove single characters that aren't digits or useful symbols (e.g. stray '|', '~', '_')
    // Keep letters, digits, %, /, ., -
    cleaned = cleaned.replaceAll(RegExp(r'[|~_]'), '');

    // Fix common unit errors
    cleaned = cleaned.replaceAll(RegExp(r'mg/d1', caseSensitive: false), 'mg/dL');
    cleaned = cleaned.replaceAll(RegExp(r'mg/al', caseSensitive: false), 'mg/dL');
    cleaned = cleaned.replaceAll(RegExp(r'g/d1', caseSensitive: false), 'g/dL'); 
    
    return cleaned.trim();
  }

  void dispose() {
    _textRecognizer.close();
  }
}
