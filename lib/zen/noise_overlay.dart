import 'dart:math' as math;

import 'package:flutter/material.dart';

class NoiseOverlay extends StatelessWidget {
  const NoiseOverlay({
    super.key,
    this.opacity = 0.06,
    this.density = 1.0,
  });

  final double opacity;
  final double density;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: CustomPaint(
            painter: _NoisePainter(density: density),
            size: Size.infinite,
          ),
        ),
      ),
    );
  }
}

class _NoisePainter extends CustomPainter {
  _NoisePainter({required this.density});

  final double density;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final seed = (size.width * 31 + size.height * 17).round();
    final rand = _SeededRand(seed);

    final specks = (900 * density).clamp(200, 2400).round();
    final paint = Paint()..blendMode = BlendMode.screen;

    for (var i = 0; i < specks; i++) {
      final x = rand.nextDouble() * size.width;
      final y = rand.nextDouble() * size.height;
      final r = 0.35 + rand.nextDouble() * 0.9;
      final a = 0.08 + rand.nextDouble() * 0.22;

      paint.color = Color.fromRGBO(255, 255, 255, a);
      canvas.drawCircle(Offset(x, y), r, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _NoisePainter oldDelegate) {
    return oldDelegate.density != density;
  }
}

class _SeededRand {
  _SeededRand(int seed) : _state = seed == 0 ? 1 : seed;

  int _state;

  double nextDouble() {
    _state = 1664525 * _state + 1013904223;
    final value = (_state & 0x7fffffff) / 0x7fffffff;
    return math.min(0.999999999, value);
  }
}

