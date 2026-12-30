import 'package:mediapipe_vision/mediapipe_vision.dart';

class ModelDownloadService {
  /// Checks whether the hand-landmarker model is already available locally.
  Future<bool> isHandLandmarkerAvailable() async {
    final model = await ModelStore().find(VisionModels.handLandmarker);
    return model != null;
  }

  /// Downloads the model if it is not already available.
  Future<void> downloadHandLandmarker() async {
    ModelStore.allowDownloads = true;
    await ModelStore().prefetch(VisionModels.handLandmarker);
  }

  Future<HandLandmarker> createHandLandmarker() async {
    ModelStore.allowDownloads = true;

    return HandLandmarker.create(
      HandLandmarkerOptions(
        model: VisionModels.handLandmarker,
        runningMode: RunningMode.liveStream,
        numHands: 2,
      ),
    );
  }
}
