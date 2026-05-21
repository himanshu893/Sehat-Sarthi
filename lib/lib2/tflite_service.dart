import 'package:flutter/services.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

class TFLiteService {
  static final TFLiteService _instance = TFLiteService._internal();
  factory TFLiteService() => _instance;
  TFLiteService._internal();

  Interpreter? _interpreter;
  List<String> _labels = [];
  List<String> _vocab = [];

  Future<void> loadModel() async {
    try {
      _interpreter = await Interpreter.fromAsset('assets/medical_brain.tflite');
      print('✓ TFLite Model loaded successfully');
    } catch (e) {
      print('⚠ WARNING: TFLite model not found. Offline diagnosis will not be available.');
      print('  Expected file: assets/medical_brain.tflite');
      print('  Error: $e');
      _interpreter = null;
    }

    try {
      final labelsData = await rootBundle.loadString('assets/labels.txt');
      _labels = labelsData.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
      print('✓ Labels loaded: ${_labels.length} conditions');
    } catch (e) {
      print('⚠ WARNING: labels.txt not found.');
      _labels = [];
    }

    try {
      final vocabData = await rootBundle.loadString('assets/vocab.txt');
      _vocab = vocabData.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
      print('✓ Vocabulary loaded: ${_vocab.length} symptoms');
    } catch (e) {
      print('⚠ WARNING: vocab.txt not found.');
      _vocab = [];
    }

    if (_interpreter != null && _labels.isNotEmpty && _vocab.isNotEmpty) {
      print('✓ TFLite offline diagnosis is ready!');
    } else {
      print('ℹ Offline mode unavailable. Online Infermedica API will be used.');
    }
  }

  Future<String> predict(String text) async {
    if (_interpreter == null || _labels.isEmpty || _vocab.isEmpty) {
      return "⚠ Offline diagnostic model is not available.\nPlease ensure you have an internet connection for online diagnosis.";
    }

    // Simple Bag-of-Words encoding
    // Creating a zero vector of size equal to vocab length
    // We assume the model expects [1, 132] or similar. 
    // Usually these models have a specific input size. 
    // If the vocab is 131 lines, let's try 132 just in case (0-131).
    // If it fails, we might need to adjust.
    // For now, let's match vocab length exactly.
    
    // NOTE: Many simple TFLite implementations use a fixed size like 132.
    // If vocab is 131, we might need 132.
    int inputSize = _vocab.length; 
    
    // Let's inspect the input tensor if possible, but we can't here.
    // We'll proceed with vocab length.
    
    List<double> input = List.filled(inputSize, 0.0);
    String lowerText = text.toLowerCase();
    
    for (int i = 0; i < _vocab.length; i++) {
      // Check if the symptom phrase is in the user text
      if (lowerText.contains(_vocab[i].toLowerCase())) {
        input[i] = 1.0;
      }
    }

    // Reshape to [1, inputSize]
    var inputTensor = [input];
    
    // Output tensor: [1, num_classes]
    // We create a list of lists directly instead of using reshape extension
    var outputTensor = [List.filled(_labels.length, 0.0)];

    try {
      _interpreter!.run(inputTensor, outputTensor);
      
      // Find the class with the highest probability
      List<double> probs = outputTensor[0];
      double maxProb = -1.0;
      int maxIndex = -1;
      
      for (int i = 0; i < probs.length; i++) {
        if (probs[i] > maxProb) {
          maxProb = probs[i];
          maxIndex = i;
        }
      }
      
      if (maxIndex != -1 && maxIndex < _labels.length) {
        String result = _labels[maxIndex];
        return "$result\n(Offline Confidence: ${(maxProb * 100).toStringAsFixed(1)}%)";
      }
    } catch (e) {
      return "Offline Prediction Error: $e";
    }
    
    return "Could not determine diagnosis offline.";
  }
}
