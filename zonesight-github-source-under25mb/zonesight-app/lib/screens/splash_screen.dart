import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Launch splash — recreated IN CODE from the reference video
/// (designs/zonesight-splash-reference.mp4 is reference only and is
/// never embedded or played).
///
/// ~5 second sequence on a black background:
/// 1. Gold streak sweeps in from the left, cyan streak from the right.
/// 2. They collide at centre in a spark / particle burst.
/// 3. "ZoneSight" (gold) + "AI" (cyan) reveal, "by Omnix Global"
///    beneath, with a floor reflection.
/// 4. Metallic Z mark (drawn with a CustomPainter) + wordmark.
/// 5. "Loading..." with a gold-to-cyan gradient progress bar.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 5000),
    )..forward();
    _ctrl.addStatusListener((status) {
      if (status == AnimationStatus.completed) widget.onDone();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = _ctrl.value;
        // Phase windows (0..1 of the 5s timeline).
        final streakIn = _phase(t, 0.0, 0.28);
        final burst = _phase(t, 0.28, 0.44);
        final wordmark = _phase(t, 0.44, 0.68);
        final zMark = _phase(t, 0.68, 0.84);
        final loading = _phase(t, 0.84, 1.0);
        return Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            fit: StackFit.expand,
            children: [
              // Streaks: gold from left, cyan from right.
              if (streakIn > 0 && burst < 1)
                CustomPaint(
                  painter: _StreakPainter(
                    progress: streakIn,
                    burst: burst,
                  ),
                ),
              // Wordmark reveal.
              if (wordmark > 0)
                Center(
                  child: Opacity(
                    opacity: wordmark,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _reflectedText('ZoneSight', ZsColors.gold, 54),
                            const SizedBox(width: 10),
                            _reflectedText('AI', ZsColors.cyan, 54),
                          ],
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'by Omnix Global',
                          style: TextStyle(
                            color: Color(0xFFB8BEC9),
                            fontSize: 18,
                            letterSpacing: 3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              // Metallic Z mark.
              if (zMark > 0)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 110,
                  child: Opacity(
                    opacity: zMark,
                    child: Center(
                      child: SizedBox(
                        width: 72,
                        height: 72,
                        child: CustomPaint(painter: _ZMarkPainter()),
                      ),
                    ),
                  ),
                ),
              // Loading bar.
              if (loading > 0)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 48,
                  child: Column(
                    children: [
                      const Text('Loading...',
                          style: TextStyle(
                              color: ZsColors.muted, fontSize: 13)),
                      const SizedBox(height: 10),
                      Center(
                        child: Container(
                          width: 260,
                          height: 4,
                          decoration: BoxDecoration(
                            color: const Color(0xFF1C222B),
                            borderRadius: BorderRadius.circular(2),
                          ),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                              width: 260 * loading,
                              height: 4,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(2),
                                gradient: const LinearGradient(colors: [
                                  ZsColors.gold,
                                  ZsColors.cyan,
                                ]),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  double _phase(double t, double start, double end) =>
      ((t - start) / (end - start)).clamp(0.0, 1.0);

  /// Word with a subtle floor reflection (flipped, faded copy).
  Widget _reflectedText(String text, Color color, double size) {
    final main = Text(
      text,
      style: TextStyle(
        color: color,
        fontSize: size,
        fontWeight: FontWeight.w800,
        letterSpacing: 1,
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        main,
        const SizedBox(height: 2),
        Transform(
          alignment: Alignment.center,
          transform: Matrix4.rotationX(math.pi),
          child: Opacity(
            opacity: 0.18,
            child: Text(
              text,
              style: TextStyle(
                color: color,
                fontSize: size,
                fontWeight: FontWeight.w800,
                letterSpacing: 1,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Gold streak from the left + cyan streak from the right, colliding
/// in a spark/particle burst at centre.
class _StreakPainter extends CustomPainter {
  _StreakPainter({required this.progress, required this.burst});

  final double progress;
  final double burst;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height * 0.42;
    final goldPaint = Paint()
      ..color = ZsColors.gold
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final cyanPaint = Paint()
      ..color = ZsColors.cyan
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final cx = size.width / 2;
    // Streaks travel toward the centre.
    final goldX = -20 + (cx + 20) * progress;
    final cyanX = size.width + 20 - (cx + 20) * progress;
    if (burst < 1) {
      canvas.drawLine(Offset(goldX - 160, cy), Offset(goldX, cy), goldPaint);
      canvas.drawLine(Offset(cyanX, cy), Offset(cyanX + 160, cy), cyanPaint);
    }
    // Spark burst: particles radiate from the centre.
    if (burst > 0) {
      final rng = math.Random(42);
      for (var i = 0; i < 42; i++) {
        final angle = rng.nextDouble() * math.pi * 2;
        final dist = rng.nextDouble() * 90 * burst;
        final x = cx + math.cos(angle) * dist;
        final y = cy + math.sin(angle) * dist * 0.6;
        final color = i.isEven ? ZsColors.gold : ZsColors.cyan;
        canvas.drawCircle(
          Offset(x, y),
          (1 - burst) * 3 + 1,
          Paint()..color = color.withOpacity(1 - burst * 0.7),
        );
      }
      canvas.drawCircle(
        Offset(cx, cy),
        26 * (1 - burst) + 4,
        Paint()
          ..color = Colors.white.withOpacity((1 - burst) * 0.9),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _StreakPainter old) =>
      old.progress != progress || old.burst != burst;
}

/// Metallic Z mark: gold outline Z with a cyan rising arrow inside.
class _ZMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final zPath = Path()
      ..moveTo(w * 0.12, h * 0.18)
      ..lineTo(w * 0.88, h * 0.18)
      ..lineTo(w * 0.22, h * 0.82)
      ..lineTo(w * 0.88, h * 0.82);
    canvas.drawPath(
      zPath,
      Paint()
        ..color = ZsColors.gold
        ..strokeWidth = 7
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    // Cyan rising arrow inside the Z.
    final arrow = Path()
      ..moveTo(w * 0.34, h * 0.62)
      ..lineTo(w * 0.58, h * 0.34)
      ..lineTo(w * 0.58, h * 0.46)
      ..lineTo(w * 0.72, h * 0.30)
      ..lineTo(w * 0.56, h * 0.30)
      ..lineTo(w * 0.58, h * 0.18)
      ..lineTo(w * 0.34, h * 0.46)
      ..close();
    canvas.drawPath(
      arrow,
      Paint()
        ..color = ZsColors.cyan
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
