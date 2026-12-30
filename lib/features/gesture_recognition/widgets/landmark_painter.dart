import 'package:material_ui/material_ui.dart';

class LandmarkPainter extends CustomPainter {
  const LandmarkPainter({required this.hands, this.mirrorHorizontally = false});

  final List<List<dynamic>> hands;
  final bool mirrorHorizontally;

  static const connections = <List<int>>[
    [0, 1],
    [1, 2],
    [2, 3],
    [3, 4],
    [0, 5],
    [5, 6],
    [6, 7],
    [7, 8],
    [5, 9],
    [9, 10],
    [10, 11],
    [11, 12],
    [9, 13],
    [13, 14],
    [14, 15],
    [15, 16],
    [13, 17],
    [17, 18],
    [18, 19],
    [19, 20],
    [0, 17],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = const Color(0xFFB9F3D4)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;

    final pointPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    for (final hand in hands) {
      if (hand.length < 21) continue;

      Offset point(int index) {
        final landmark = hand[index];

        final x = (landmark.x as num).toDouble();
        final y = (landmark.y as num).toDouble();

        final adjustedX = mirrorHorizontally ? 1 - x : x;

        return Offset(adjustedX * size.width, y * size.height);
      }

      for (final pair in connections) {
        canvas.drawLine(point(pair[0]), point(pair[1]), linePaint);
      }

      for (int i = 0; i < 21; i++) {
        canvas.drawCircle(point(i), 4, pointPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant LandmarkPainter oldDelegate) {
    return oldDelegate.hands != hands ||
        oldDelegate.mirrorHorizontally != mirrorHorizontally;
  }
}
