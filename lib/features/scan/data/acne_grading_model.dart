import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

class AcneGradingModel {
  static const int _inputSize = 224;
  static const int gradeCount = 4;

  Interpreter? _interpreter;

  Future<void> load() async {
    _interpreter ??= await Interpreter.fromAsset(
      'assets/models/acne_grading.tflite',
    );
  }

  List<double> predict(Uint8List imageBytes) {
    final interpreter = _interpreter;
    if (interpreter == null) {
      throw StateError('Load the acne grading model before using it.');
    }

    final decoded = img.decodeImage(imageBytes);
    if (decoded == null) {
      throw const FormatException('Could not read this image.');
    }

    final resized = img.copyResize(
      decoded,
      width: _inputSize,
      height: _inputSize,
      interpolation: img.Interpolation.linear,
    );

    final input = <List<List<List<double>>>>[
      List.generate(
        _inputSize,
        (y) => List.generate(_inputSize, (x) {
          final pixel = resized.getPixel(x, y);
          return <double>[
            pixel.r.toDouble(),
            pixel.g.toDouble(),
            pixel.b.toDouble(),
          ];
        }),
      ),
    ];
    // sdsdsdsddksamdk
    final output = <List<double>>[List<double>.filled(gradeCount, 0)];

    interpreter.run(input, output);
    return List<double>.from(output[0]);
  }

  void close() {
    _interpreter?.close();
    _interpreter = null;
  }
}
