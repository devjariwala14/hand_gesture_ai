import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';
import 'package:share_plus/share_plus.dart';

import '../services/asl_classifier.dart';
import '../services/model_download_service.dart';
import '../utils/rgba_rotation.dart';
import '../utils/yuv420_converter.dart';
import '../widgets/landmark_painter.dart';

class RecognitionScreen extends StatefulWidget {
  const RecognitionScreen({super.key});

  @override
  State<RecognitionScreen> createState() => _RecognitionScreenState();
}

class _RecognitionScreenState extends State<RecognitionScreen> {
  final _modelService = ModelDownloadService();
  final _classifier = AslClassifier();

  final _sentenceController = TextEditingController();
  final FlutterTts _flutterTts = FlutterTts();

  CameraController? _camera;
  HandLandmarker? _landmarker;

  StreamSubscription<HandLandmarkerResult>? _resultSubscription;

  int _frameCount = 0;
  int _lastTimestamp = -1;

  List<List<dynamic>> _hands = [];

  final List<AslPrediction?> _predictionHistory = [];

  AslPrediction? _currentPrediction;

  String? _lastCommittedLabel;

  bool _downloading = false;
  bool _startingCamera = false;
  bool _streaming = false;
  bool _classifierReady = false;
  bool _modelAvailable = false;
  bool _checkingModel = true;
  bool _isSpeaking = false;

  String _status = 'Initialize the ASL model to begin.';
  String? _error;

  final Stopwatch _clock = Stopwatch();

  static const double _confidenceThreshold = 0.70;
  static const int _historyLength = 7;
  static const int _requiredVotes = 5;

  @override
  void initState() {
    super.initState();
    _initializeTts();
    _checkModelAvailability();
  }

  Future<void> _initializeTts() async {
    try {
      await _flutterTts.setLanguage('en-US');
      await _flutterTts.setSpeechRate(0.48);
      await _flutterTts.setPitch(1.0);
      await _flutterTts.setVolume(1.0);

      _flutterTts.setCompletionHandler(() {
        if (!mounted) return;
        setState(() => _isSpeaking = false);
      });

      _flutterTts.setCancelHandler(() {
        if (!mounted) return;
        setState(() => _isSpeaking = false);
      });

      _flutterTts.setErrorHandler((message) {
        if (!mounted) return;

        setState(() => _isSpeaking = false);
        _showMessage('Text-to-speech error: $message');
      });
    } catch (e) {
      debugPrint('TTS initialization failed: $e');
    }
  }

  Future<void> _speakText() async {
    final text = _sentenceController.text.trim();

    if (text.isEmpty) {
      _showMessage('Please enter or recognize some text first.');
      return;
    }

    try {
      await _flutterTts.stop();
      await _flutterTts.setLanguage('en-US');
      await _flutterTts.setSpeechRate(0.48);

      if (!mounted) return;

      setState(() => _isSpeaking = true);

      await _flutterTts.speak(text);
    } catch (e) {
      if (!mounted) return;

      setState(() => _isSpeaking = false);
      _showMessage('Could not speak the text: $e');
    }
  }

  Future<void> _stopSpeaking() async {
    try {
      await _flutterTts.stop();

      if (!mounted) return;

      setState(() => _isSpeaking = false);
    } catch (e) {
      _showMessage('Could not stop speech: $e');
    }
  }

  Future<void> _shareText() async {
    final text = _sentenceController.text.trim();

    if (text.isEmpty) {
      _showMessage('Please enter or recognize some text first.');
      return;
    }

    try {
      await SharePlus.instance.share(
        ShareParams(text: text, title: 'ASL Recognition Text'),
      );
    } catch (e) {
      if (!mounted) return;
      _showMessage('Could not share the text: $e');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _checkModelAvailability() async {
    try {
      final available = await _modelService.isHandLandmarkerAvailable();

      if (!mounted) return;

      setState(() {
        _modelAvailable = available;
        _checkingModel = false;

        if (available) {
          _status = 'Model ready. Starting camera...';
        }
      });

      // Automatically start camera when model is available.
      if (available && mounted) {
        await _startCamera();
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _checkingModel = false;
        _error = 'Could not check hand model: $e';
      });
    }
  }

  Future<void> _downloadModel() async {
    setState(() {
      _downloading = true;
      _error = null;
      _status = 'Downloading hand detection model…';
    });

    try {
      await _modelService.downloadHandLandmarker();

      if (!mounted) return;

      setState(() {
        _modelAvailable = true;
        _status = 'Model downloaded. Starting camera...';
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _error = 'Model download failed: $e';
      });
    } finally {
      if (mounted) {
        setState(() => _downloading = false);
      }
    }

    // Automatically start camera after successful download.
    if (mounted && _modelAvailable) {
      await _startCamera();
    }
  }

  Future<void> _initializeClassifier() async {
    if (_classifierReady) return;

    setState(() {
      _status = 'Loading ASL alphabet classifier…';
      _error = null;
    });

    await _classifier.initialize();

    if (!mounted) return;

    setState(() {
      _classifierReady = true;
      _status = 'ASL classifier ready.';
    });
  }

  Future<void> _startCamera() async {
    if (_startingCamera || _streaming) return;

    setState(() {
      _startingCamera = true;
      _error = null;
    });

    CameraController? camera;
    HandLandmarker? landmarker;
    StreamSubscription<HandLandmarkerResult>? subscription;

    try {
      await _initializeClassifier();

      final cameras = await availableCameras();

      if (cameras.isEmpty) {
        throw StateError('No camera was found.');
      }

      final selected = cameras.firstWhere(
        (item) => item.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );

      camera = CameraController(
        selected,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );

      await camera.initialize();

      landmarker = await _modelService.createHandLandmarker();

      subscription = landmarker.results.listen(
        _handleLandmarkerResult,
        onError: (Object error) {
          if (!mounted) return;

          setState(() {
            _error = 'Hand detection error: $error';
          });
        },
      );

      _camera = camera;
      _landmarker = landmarker;
      _resultSubscription = subscription;

      _frameCount = 0;
      _lastTimestamp = -1;

      _resetPredictionHistory();

      _clock
        ..reset()
        ..start();

      await camera.startImageStream(_processFrame);

      if (!mounted) {
        await _stopResources();
        return;
      }

      setState(() {
        _streaming = true;
        _status = 'Show an ASL letter to the camera.';
      });
    } catch (e) {
      if (_camera == null && camera != null) {
        try {
          if (camera.value.isStreamingImages) {
            await camera.stopImageStream();
          }
        } catch (_) {}

        await camera.dispose();
      }

      if (_landmarker == null) {
        await subscription?.cancel();
        await landmarker?.dispose();
      }

      await _stopResources();

      if (!mounted) return;

      setState(() {
        _error = 'Could not start recognition: $e';
        _status = 'Check your camera and model files.';
      });
    } finally {
      if (mounted) {
        setState(() => _startingCamera = false);
      }
    }
  }

  void _handleLandmarkerResult(HandLandmarkerResult result) {
    if (!mounted) return;

    final hands = result.handLandmarks
        .map<List<dynamic>>((hand) => hand.cast<dynamic>())
        .toList();

    if (hands.isEmpty) {
      _resetPredictionHistory();

      setState(() {
        _hands = [];
        _currentPrediction = null;
        _lastCommittedLabel = null;
        _status = 'Show one hand to recognize an ASL letter.';
      });

      return;
    }

    AslPrediction prediction;

    try {
      // The SignBridgeAI classifier was trained for one hand.
      prediction = _classifier.predict(hands.first);
    } catch (e) {
      setState(() {
        _error = 'Prediction error: $e';
      });
      return;
    }

    _predictionHistory.add(
      prediction.confidence >= _confidenceThreshold ? prediction : null,
    );

    if (_predictionHistory.length > _historyLength) {
      _predictionHistory.removeAt(0);
    }

    final counts = <String, int>{};

    for (final item in _predictionHistory) {
      if (item == null) continue;

      counts[item.label] = (counts[item.label] ?? 0) + 1;
    }

    String? stableLabel;
    int stableVotes = 0;

    counts.forEach((label, votes) {
      if (votes > stableVotes) {
        stableLabel = label;
        stableVotes = votes;
      }
    });

    setState(() {
      _hands = hands;
      _currentPrediction = prediction;

      if (stableLabel != null &&
          stableVotes >= _requiredVotes &&
          prediction.confidence >= _confidenceThreshold) {
        _status = 'Recognized: $stableLabel';

        if (_lastCommittedLabel != stableLabel) {
          _commitLabel(stableLabel!);
          _lastCommittedLabel = stableLabel;
        }
      } else {
        _status = 'Analyzing hand shape…';
      }
    });
  }

  void _commitLabel(String label) {
    var text = _sentenceController.text;

    if (label == 'del') {
      if (text.isNotEmpty) {
        text = text.substring(0, text.length - 1);
      }
    } else if (label == 'space') {
      if (text.isNotEmpty && !text.endsWith(' ')) {
        text += ' ';
      }
    } else {
      text += label;
    }

    _sentenceController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  void _resetPredictionHistory() {
    _predictionHistory.clear();
  }

  int _getFrameRotation(CameraController camera) {
    final sensorOrientation = camera.description.sensorOrientation;
    final deviceOrientation = camera.value.deviceOrientation;

    final deviceDegrees = switch (deviceOrientation) {
      DeviceOrientation.portraitUp => 0,
      DeviceOrientation.landscapeLeft => 90,
      DeviceOrientation.portraitDown => 180,
      DeviceOrientation.landscapeRight => 270,
    };

    final isFrontCamera =
        camera.description.lensDirection == CameraLensDirection.front;

    if (isFrontCamera) {
      return (sensorOrientation + deviceDegrees) % 360;
    }

    return (sensorOrientation - deviceDegrees + 360) % 360;
  }

  void _processFrame(CameraImage image) {
    final task = _landmarker;
    final camera = _camera;

    if (task == null || camera == null) return;
    if (!_streaming && !_startingCamera) return;

    try {
      _frameCount++;

      if (_frameCount % 3 != 0) return;

      final now = _clock.elapsedMilliseconds;

      _lastTimestamp = now > _lastTimestamp ? now : _lastTimestamp + 1;

      final rgba = yuv420ToRgba(image);

      final rotation = _getFrameRotation(camera);

      final rotated = rotateRgba(rgba, image.width, image.height, rotation);

      task.detectAsync(
        VisionImage.fromPixels(
          pixels: rotated.pixels,
          width: rotated.width,
          height: rotated.height,
          format: VisionPixelFormat.rgba,
        ),
        timestampMilliseconds: _lastTimestamp,
      );
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _error = 'Frame processing error: $e';
      });
    }
  }

  Future<void> _stopResources() async {
    final camera = _camera;
    _camera = null;

    if (camera != null) {
      try {
        if (camera.value.isStreamingImages) {
          await camera.stopImageStream();
        }
      } catch (_) {}

      await camera.dispose();
    }

    await _resultSubscription?.cancel();
    _resultSubscription = null;

    final landmarker = _landmarker;
    _landmarker = null;

    await landmarker?.dispose();

    _clock.stop();
  }

  Future<void> _stopCamera() async {
    await _stopResources();

    if (!mounted) return;

    setState(() {
      _streaming = false;
      _hands = [];
      _currentPrediction = null;
      _lastCommittedLabel = null;
      _resetPredictionHistory();
      _status = 'Camera stopped.';
    });
  }

  void _clearText() {
    setState(() {
      _sentenceController.clear();
    });
  }

  @override
  void dispose() {
    unawaited(_stopResources());
    unawaited(_flutterTts.stop());

    _classifier.dispose();
    _sentenceController.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final camera = _camera;

    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;

    final previewRatio = isLandscape ? 4 / 3 : 3 / 4;

    final isFrontCamera =
        camera?.description.lensDirection == CameraLensDirection.front;

    final prediction = _currentPrediction;

    return Scaffold(
      appBar: AppBar(title: const Text('ASL Recognition')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AspectRatio(
            aspectRatio: previewRatio,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (camera != null && camera.value.isInitialized)
                    CameraPreview(camera)
                  else
                    Container(
                      color: const Color(0xFF202A27),
                      child: const Center(
                        child: Icon(
                          Icons.back_hand_outlined,
                          size: 72,
                          color: Colors.white70,
                        ),
                      ),
                    ),

                  IgnorePointer(
                    child: CustomPaint(
                      painter: LandmarkPainter(
                        hands: _hands,
                        mirrorHorizontally: isFrontCamera,
                      ),
                    ),
                  ),

                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 12,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          _status,
                          style: const TextStyle(color: Colors.white),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 18),

          // Prediction display
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFFEAF5EE),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'CURRENT SIGN',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF52745F),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        prediction == null
                            ? '--'
                            : prediction.label.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 42,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF234D37),
                        ),
                      ),
                      Text(
                        prediction == null
                            ? 'Waiting for hand…'
                            : 'Confidence: ${(prediction.confidence * 100).toStringAsFixed(1)}%',
                        style: const TextStyle(color: Color(0xFF52745F)),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.sign_language,
                  size: 54,
                  color: Color(0xFF52745F),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // Sentence builder
          const Text(
            'YOUR TEXT',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
          ),

          const SizedBox(height: 8),

          TextField(
            controller: _sentenceController,
            maxLines: 3,
            decoration: InputDecoration(
              hintText: 'Recognized letters will appear here…',
              filled: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),

          const SizedBox(height: 10),

          // Clear and Backspace
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _clearText,
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Clear'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    final text = _sentenceController.text;

                    if (text.isNotEmpty) {
                      _sentenceController.text = text.substring(
                        0,
                        text.length - 1,
                      );
                    }
                  },
                  icon: const Icon(Icons.backspace_outlined),
                  label: const Text('Backspace'),
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),

          // Text-to-Speech and Share
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _isSpeaking ? _stopSpeaking : _speakText,
                  icon: Icon(
                    _isSpeaking ? Icons.stop_circle_outlined : Icons.volume_up,
                  ),
                  label: Text(_isSpeaking ? 'Stop' : 'Speak'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: _shareText,
                  icon: const Icon(Icons.share_outlined),
                  label: const Text('Share Text'),
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),

          if (_checkingModel)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: CircularProgressIndicator(),
              ),
            )
          else if (!_modelAvailable)
            FilledButton.icon(
              onPressed: _downloading ? null : _downloadModel,
              icon: _downloading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.download_rounded),
              label: Text(
                _downloading ? 'Downloading…' : 'Download hand model',
              ),
            ),

          const SizedBox(height: 10),

          FilledButton.tonalIcon(
            onPressed: _startingCamera
                ? null
                : (_streaming ? _stopCamera : _startCamera),
            icon: Icon(_streaming ? Icons.stop : Icons.camera_alt),
            label: Text(
              _startingCamera
                  ? 'Starting…'
                  : (_streaming ? 'Stop recognition' : 'Start recognition'),
            ),
          ),

          const SizedBox(height: 16),

          Text(
            'Detected hands: ${_hands.length}',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),

          const SizedBox(height: 6),

          const Text(
            'Static ASL alphabet recognition. The classifier currently '
            'uses one hand per prediction. Dynamic signs such as J and Z '
            'will be implemented separately.',
            style: TextStyle(color: Colors.black54, height: 1.4),
          ),

          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: Colors.red)),
          ],
        ],
      ),
    );
  }
}
