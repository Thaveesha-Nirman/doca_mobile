import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

// Holds the label, explanation, confidence, and search data for one scan.
class AcneScanResult {
  const AcneScanResult({
    required this.gradeLabel,
    required this.summary,
    required this.confidence,
    required this.searchKeyword,
    required this.isAcneDetected,
  });

  final String gradeLabel;
  final String summary;
  final double confidence; // 0.0 - 1.0
  final String searchKeyword;
  final bool isAcneDetected;
}

class AcneClassifierService {
  AcneClassifierService._();
  static final AcneClassifierService instance = AcneClassifierService._();

  static const String modelAssetPath = 'assets/models/acne_model.tflite';

  /// Update these labels if your friend's notebook uses a different class order.
  static const Map<int, List<String>> _defaultLabelsByCount = {
    2: ['Clear / Non-Acne', 'Acne Detected'],
    3: ['Mild Acne', 'Moderate Acne', 'Severe Acne'],
    4: [
      'Mild Acne (Grade 1)',
      'Moderate Acne (Grade 2)',
      'Severe Acne (Grade 3)',
      'Very Severe Acne (Grade 4)',
    ],
    5: [
      'Clear Skin',
      'Mild Acne',
      'Moderate Acne',
      'Severe Acne',
      'Very Severe Acne',
    ],
  };

  Interpreter? _interpreter;

  Future<void> _ensureLoaded() async {
    if (_interpreter != null) return;

    ByteData byteData;
    try {
      byteData = await rootBundle.load(modelAssetPath);
    } catch (e) {
      debugPrint('[AcneClassifier] Asset bundle error: $e');
      throw Exception(
        'Asset not bundled ($modelAssetPath). Check pubspec.yaml indentation and run a full flutter run.',
      );
    }

    try {
      final bytes = byteData.buffer.asUint8List(
        byteData.offsetInBytes,
        byteData.lengthInBytes,
      );
      _interpreter = Interpreter.fromBuffer(bytes);
      debugPrint(
        '[AcneClassifier] Loaded OK (${bytes.lengthInBytes} bytes) | '
        'in=${_interpreter!.getInputTensor(0).shape} (${_interpreter!.getInputTensor(0).type}) | '
        'out=${_interpreter!.getOutputTensor(0).shape} (${_interpreter!.getOutputTensor(0).type})',
      );
    } catch (e) {
      debugPrint('[AcneClassifier] TFLite interpreter error: $e');
      throw Exception('TFLite load error: $e');
    }
  }

  Future<AcneScanResult> analyzeImage(File imageFile) async {
    await _ensureLoaded();
    final interpreter = _interpreter!;

    final bytes = await imageFile.readAsBytes();
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      throw Exception('Could not decode this photo. Try another image.');
    }

    final inputTensor = interpreter.getInputTensor(0);
    final outputTensor = interpreter.getOutputTensor(0);

    final inputShape = inputTensor.shape; // e.g. [1, 224, 224, 3]
    final height = inputShape.length >= 3 ? inputShape[1] : 224;
    final width = inputShape.length >= 3 ? inputShape[2] : 224;
    final isInputUint8 =
        inputTensor.type.toString().toLowerCase().contains('uint8');

    final resized = img.copyResize(decoded, width: width, height: height);

    final Object inputBuffer = isInputUint8
        ? List.generate(
            1,
            (_) => List.generate(
              height,
              (y) => List.generate(width, (x) {
                final p = resized.getPixel(x, y);
                return [p.r.toInt(), p.g.toInt(), p.b.toInt()];
              }),
            ),
          )
        : List.generate(
            1,
            (_) => List.generate(
              height,
              (y) => List.generate(width, (x) {
                final p = resized.getPixel(x, y);
                // Standard 0..1 float normalization
                return [p.r / 255.0, p.g / 255.0, p.b / 255.0];
              }),
            ),
          );

    final numClasses = outputTensor.shape.last;
    final isOutputUint8 =
        outputTensor.type.toString().toLowerCase().contains('uint8');

    List<double> scores;
    if (isOutputUint8) {
      final rawOut = List.generate(1, (_) => List<int>.filled(numClasses, 0));
      interpreter.run(inputBuffer, rawOut);
      scores = rawOut.first.map((v) => v / 255.0).toList();
    } else {
      final rawOut =
          List.generate(1, (_) => List<double>.filled(numClasses, 0.0));
      interpreter.run(inputBuffer, rawOut);
      scores = rawOut.first;
    }

    debugPrint('[AcneClassifier] Raw scores: $scores');

    // Handle single-output binary sigmoid model
    if (scores.length == 1) {
      final p = scores.first.clamp(0.0, 1.0);
      final detected = p >= 0.5;
      return AcneScanResult(
        gradeLabel: detected ? 'Acne Detected' : 'Low Acne Signs',
        summary: detected
            ? 'Possible acne features detected. Browse related community journeys below.'
            : 'Few acne signs detected. You can still browse acne journeys for reference.',
        confidence: detected ? p : (1.0 - p),
        searchKeyword: 'acne',
        isAcneDetected: detected,
      );
    }

    // Convert raw logits to probabilities if needed
    final probs = _normalizeProbabilities(scores);

    int bestIdx = 0;
    double bestProb = probs.first;
    for (int i = 1; i < probs.length; i++) {
      if (probs[i] > bestProb) {
        bestProb = probs[i];
        bestIdx = i;
      }
    }

    final labels = _defaultLabelsByCount[probs.length];
    final label = (labels != null && bestIdx < labels.length)
        ? labels[bestIdx]
        : 'Acne (Grade ${bestIdx + 1})';

    final isClear = label.toLowerCase().contains('clear') ||
        label.toLowerCase().contains('non-acne');

    return AcneScanResult(
      gradeLabel: label,
      summary: isClear
          ? 'Minimal visible acne indicators found in this photo.'
          : 'Visual features resemble $label. Explore similar community posts and recovery journeys.',
      confidence: bestProb.clamp(0.0, 1.0),
      searchKeyword: 'acne',
      isAcneDetected: !isClear,
    );
  }

  List<double> _normalizeProbabilities(List<double> raw) {
    final sum = raw.fold<double>(0.0, (a, b) => a + b);
    final allInRange = raw.every((v) => v >= 0.0 && v <= 1.0);
    if (allInRange && (sum - 1.0).abs() < 0.08) {
      return raw;
    }
    final maxVal = raw.reduce(math.max);
    final exps = raw.map((v) => math.exp(v - maxVal)).toList();
    final expSum = exps.fold<double>(0.0, (a, b) => a + b);
    if (expSum <= 0) return raw;
    return exps.map((v) => v / expSum).toList();
  }

  // Release the model from memory when the classifier is disposed.
  void dispose() {
    _interpreter?.close();
    _interpreter = null;
  }
}
