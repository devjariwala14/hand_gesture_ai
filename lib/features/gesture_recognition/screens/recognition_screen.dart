import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';
import 'package:share_plus/share_plus.dart';

import '../../ads/widgets/banner_ad_widget.dart';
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

  static const _ink = Color(0xFF17213A);
  static const _signal = Color(0xFFFFC83D);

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
    return Scaffold(
      backgroundColor: _ink,
      body: Column(
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) => Stack(
                fit: StackFit.expand,
                children: [
                  _buildCamera(context),

                  Positioned(top: 0, left: 0, right: 0, child: _buildTopBar()),

                  Align(
                    alignment: Alignment.bottomCenter,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: constraints.maxHeight * 0.62,
                      ),
                      child: _buildPanel(),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Fixed bottom AdMob banner.
          const BannerAdWidget(),
        ],
      ),
    );
  }

  Widget _buildCamera(BuildContext context) {
    final camera = _camera;

    final size = camera != null && camera.value.isInitialized
        ? camera.value.previewSize
        : null;

    if (camera == null || size == null) {
      return const Align(
        alignment: Alignment(0, -0.4),
        child: Icon(Icons.back_hand_outlined, size: 96, color: Colors.white38),
      );
    }

    final portrait = MediaQuery.of(context).orientation == Orientation.portrait;

    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: portrait ? size.height : size.width,
          height: portrait ? size.width : size.height,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CameraPreview(camera),
              CustomPaint(
                painter: LandmarkPainter(
                  hands: _hands,
                  mirrorHorizontally:
                      camera.description.lensDirection ==
                      CameraLensDirection.front,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 12, 0),
        child: Row(
          children: [
            const Expanded(
              child: Text(
                'HandGesture AI',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  shadows: [Shadow(blurRadius: 8)],
                ),
              ),
            ),
            IconButton.filledTonal(
              tooltip: _streaming ? 'Stop camera' : 'Start camera',
              onPressed: _startingCamera
                  ? null
                  : (_streaming ? _stopCamera : _startCamera),
              icon: Icon(_streaming ? Icons.videocam_off : Icons.videocam),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPanel() {
    final prediction = _currentPrediction;

    final votes = prediction == null
        ? 0
        : _predictionHistory
              .where((item) => item?.label == prediction.label)
              .length;

    final hold = (votes / _requiredVotes).clamp(0.0, 1.0);

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  SizedBox.square(
                    dimension: 76,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CircularProgressIndicator(
                          value: hold,
                          strokeWidth: 6,
                          color: _signal,
                          backgroundColor: const Color(0xFFE8EAF0),
                        ),
                        Center(
                          child: Text(
                            switch (prediction?.label) {
                              null => '–',
                              'space' => '␣',
                              'del' => '⌫',
                              final String label => label,
                            },
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 34,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _status,
                          style: const TextStyle(
                            color: _ink,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (prediction != null)
                          Text(
                            '${(prediction.confidence * 100).round()}% sure',
                            style: const TextStyle(color: Colors.black54),
                          ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 16),

              TextField(
                controller: _sentenceController,
                minLines: 1,
                maxLines: 3,
                style: const TextStyle(fontSize: 24, color: _ink),
                decoration: const InputDecoration(
                  hintText: 'Fingerspell or type here',
                ),
              ),

              const SizedBox(height: 8),

              Row(
                children: [
                  IconButton(
                    tooltip: 'Delete letter',
                    icon: const Icon(Icons.backspace_outlined),
                    onPressed: () {
                      final text = _sentenceController.text;

                      if (text.isEmpty) return;

                      _sentenceController.text = text.substring(
                        0,
                        text.length - 1,
                      );
                    },
                  ),

                  IconButton(
                    tooltip: 'Clear text',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: _clearText,
                  ),

                  IconButton(
                    tooltip: 'Share text',
                    icon: const Icon(Icons.share_outlined),
                    onPressed: _shareText,
                  ),

                  const Spacer(),

                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: _ink,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(120, 52),
                    ),
                    onPressed: _isSpeaking ? _stopSpeaking : _speakText,
                    icon: Icon(_isSpeaking ? Icons.stop : Icons.volume_up),
                    label: Text(_isSpeaking ? 'Stop' : 'Speak'),
                  ),
                ],
              ),

              if (!_checkingModel && !_modelAvailable) ...[
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _downloading ? null : _downloadModel,
                  icon: const Icon(Icons.download_rounded),
                  label: Text(
                    _downloading ? 'Downloading…' : 'Download hand model',
                  ),
                ),
              ],

              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: Colors.red)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
