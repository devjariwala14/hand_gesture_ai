import 'dart:typed_data';
import 'package:camera/camera.dart';

/// Converts Android CameraImage YUV_420_888 planes to tightly packed RGBA.
/// This simple CPU implementation is intended for the first working prototype.
/// For production, move conversion to native/GPU code or use a native image path.
Uint8List yuv420ToRgba(CameraImage image) {
  if (image.planes.length < 3) {
    throw StateError('Expected three YUV420 camera planes.');
  }

  final width = image.width;
  final height = image.height;
  final yPlane = image.planes[0];
  final uPlane = image.planes[1];
  final vPlane = image.planes[2];

  final yBytes = yPlane.bytes;
  final uBytes = uPlane.bytes;
  final vBytes = vPlane.bytes;
  final yRowStride = yPlane.bytesPerRow;
  final uRowStride = uPlane.bytesPerRow;
  final vRowStride = vPlane.bytesPerRow;
  final uPixelStride = uPlane.bytesPerPixel ?? 1;
  final vPixelStride = vPlane.bytesPerPixel ?? 1;

  final rgba = Uint8List(width * height * 4);
  var out = 0;

  for (var y = 0; y < height; y++) {
    final yRow = y * yRowStride;
    final uvRowU = (y >> 1) * uRowStride;
    final uvRowV = (y >> 1) * vRowStride;

    for (var x = 0; x < width; x++) {
      final yValue = yBytes[yRow + x].toDouble();
      final uvIndexU = uvRowU + (x >> 1) * uPixelStride;
      final uvIndexV = uvRowV + (x >> 1) * vPixelStride;
      final u = uBytes[uvIndexU].toDouble() - 128.0;
      final v = vBytes[uvIndexV].toDouble() - 128.0;

      final yy = (yValue - 16.0).clamp(0.0, 255.0) * 1.164;
      final r = (yy + 1.596 * v).clamp(0.0, 255.0).round();
      final g = (yy - 0.392 * u - 0.813 * v)
          .clamp(0.0, 255.0)
          .round();
      final b = (yy + 2.017 * u).clamp(0.0, 255.0).round();

      rgba[out++] = r;
      rgba[out++] = g;
      rgba[out++] = b;
      rgba[out++] = 255;
    }
  }
  return rgba;
}
