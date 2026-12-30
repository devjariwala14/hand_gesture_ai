import 'dart:typed_data';

class RotatedRgba {
  const RotatedRgba({
    required this.pixels,
    required this.width,
    required this.height,
  });

  final Uint8List pixels;
  final int width;
  final int height;
}

RotatedRgba rotateRgba(Uint8List source, int width, int height, int rotation) {
  final normalizedRotation = rotation % 360;

  if (normalizedRotation == 0) {
    return RotatedRgba(pixels: source, width: width, height: height);
  }

  if (![90, 180, 270].contains(normalizedRotation)) {
    throw ArgumentError('Rotation must be 0, 90, 180 or 270.');
  }

  final outputWidth = normalizedRotation == 90 || normalizedRotation == 270
      ? height
      : width;

  final outputHeight = normalizedRotation == 90 || normalizedRotation == 270
      ? width
      : height;

  final output = Uint8List(source.length);

  for (int y = 0; y < height; y++) {
    for (int x = 0; x < width; x++) {
      int newX;
      int newY;

      switch (normalizedRotation) {
        case 90:
          newX = height - 1 - y;
          newY = x;
          break;

        case 180:
          newX = width - 1 - x;
          newY = height - 1 - y;
          break;

        case 270:
          newX = y;
          newY = width - 1 - x;
          break;

        default:
          newX = x;
          newY = y;
      }

      final sourceIndex = (y * width + x) * 4;
      final targetIndex = (newY * outputWidth + newX) * 4;

      output[targetIndex] = source[sourceIndex];
      output[targetIndex + 1] = source[sourceIndex + 1];
      output[targetIndex + 2] = source[sourceIndex + 2];
      output[targetIndex + 3] = source[sourceIndex + 3];
    }
  }

  return RotatedRgba(pixels: output, width: outputWidth, height: outputHeight);
}
