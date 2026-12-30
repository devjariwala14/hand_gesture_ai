import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_litert/flutter_litert.dart';

class AslPrediction {
  const AslPrediction({
    required this.label,
    required this.confidence,
    required this.index,
  });

  final String label;
  final double confidence;
  final int index;
}

class AslClassifier {
  Interpreter? _interpreter;
  Map<String, dynamic> _labels = {};

  bool get isReady => _interpreter != null;

  Future<void> initialize() async {
    if (isReady) return;

    final labelsString = await rootBundle.loadString(
      'assets/models/labels_static_landmark.json',
    );

    final decoded = jsonDecode(labelsString) as Map<String, dynamic>;

    final interpreter = await Interpreter.fromAsset(
      'assets/models/static_landmark_model.tflite',
    );

    try {
      interpreter.allocateTensors();

      final inputShape = interpreter.getInputTensor(0).shape;
      final outputShape = interpreter.getOutputTensor(0).shape;

      if (inputShape.length != 2 || inputShape[0] != 1 || inputShape[1] != 63) {
        throw StateError('Unexpected model input shape: $inputShape');
      }

      if (outputShape.length != 2 ||
          outputShape[0] != 1 ||
          outputShape[1] != decoded.length) {
        throw StateError(
          'Model output shape $outputShape does not match '
          '${decoded.length} labels.',
        );
      }

      for (var i = 0; i < decoded.length; i++) {
        if (!decoded.containsKey('$i')) {
          throw StateError('Missing label index $i.');
        }
      }

      _interpreter = interpreter;
      _labels = decoded;
    } catch (_) {
      interpreter.close();
      rethrow;
    }
  }

  List<double> normalizeLandmarks(List<dynamic> landmarks) {
    if (landmarks.length != 21) {
      throw ArgumentError('Exactly 21 landmarks are required.');
    }

    final points = <List<double>>[];

    for (final landmark in landmarks) {
      points.add([
        (landmark.x as num).toDouble(),
        (landmark.y as num).toDouble(),
        (landmark.z as num).toDouble(),
      ]);
    }

    final wrist = points.first;

    final relative = points.map((point) {
      return [point[0] - wrist[0], point[1] - wrist[1], point[2] - wrist[2]];
    }).toList();

    double maxValue = 0;

    for (final point in relative) {
      for (final value in point) {
        maxValue = math.max(maxValue, value.abs());
      }
    }

    if (maxValue > 0) {
      for (final point in relative) {
        for (var i = 0; i < 3; i++) {
          point[i] /= maxValue;
        }
      }
    }

    return relative.expand((point) => point).toList();
  }

  AslPrediction predict(List<dynamic> landmarks) {
    final interpreter = _interpreter;

    if (interpreter == null) {
      throw StateError('Classifier has not been initialized.');
    }

    final features = normalizeLandmarks(landmarks);

    final input = [features];

    final outputSize = interpreter.getOutputTensor(0).shape[1];

    final output = [List<double>.filled(outputSize, 0)];

    interpreter.run(input, output);

    final probabilities = output.first;

    var bestIndex = 0;
    var bestConfidence = probabilities[0];

    for (var i = 1; i < probabilities.length; i++) {
      if (probabilities[i] > bestConfidence) {
        bestConfidence = probabilities[i];
        bestIndex = i;
      }
    }

    return AslPrediction(
      label: _labels['$bestIndex'].toString(),
      confidence: bestConfidence,
      index: bestIndex,
    );
  }

  void dispose() {
    _interpreter?.close();
    _interpreter = null;
  }
}
