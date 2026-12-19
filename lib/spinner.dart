import 'dart:math';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

const _glow = Color(0xff4b5cff);
const _tube = Color(0xff8197ff);
const _core = Color(0xffe4eaff);
const _arcSweep = 140 * pi / 180;

class ZorgSpinner extends StatefulWidget {
  const ZorgSpinner({super.key, this.size = 20});

  final double size;

  @override
  State<ZorgSpinner> createState() => _ZorgSpinnerState();
}

class _ZorgSpinnerState extends State<ZorgSpinner>
    with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _turn.stop();
    } else if (!_turn.isAnimating) {
      _turn.repeat();
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: widget.size,
      child: CustomPaint(
        painter: _RingPainter(
          _turn,
          core: Theme.of(context).brightness == Brightness.dark,
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.turn, {required this.core}) : super(repaint: turn);

  final Animation<double> turn;
  final bool core;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / 24;
    final center = size.center(Offset.zero);
    final radius = 9.5 * unit;
    final ring = Rect.fromCircle(center: center, radius: radius);
    Paint stroke(double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width * unit
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(
      center,
      radius,
      stroke(3)
        ..color = _glow.withValues(alpha: 0.6)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 1.8 * unit),
    );
    canvas.drawCircle(
      center,
      radius,
      stroke(3)..color = _tube.withValues(alpha: 0.2),
    );

    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..rotate(turn.value * 2 * pi + pi / 2)
      ..translate(-center.dx, -center.dy);
    Shader fade(List<Color> colors, List<double> stops) => SweepGradient(
      startAngle: pi,
      endAngle: pi + _arcSweep,
      colors: colors,
      stops: stops,
    ).createShader(ring);
    void arc(Paint paint) => canvas.drawArc(ring, pi, _arcSweep, false, paint);
    arc(
      stroke(4)
        ..shader = fade([_tube.withValues(alpha: 0), _tube], [0.2, 1])
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, unit),
    );
    arc(
      stroke(3)
        ..shader = fade(
          [_tube.withValues(alpha: 0), _tube.withValues(alpha: 0.55), _tube],
          [0, 0.3, 1],
        ),
    );
    if (core) {
      arc(
        stroke(1.3)
          ..shader = fade([_core.withValues(alpha: 0), _core], [0.35, 1]),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.core != core;
}

class ZorgDot extends StatelessWidget {
  const ZorgDot({super.key, this.size = 18});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _DotPainter(
          core: Theme.of(context).brightness == Brightness.dark,
        ),
      ),
    );
  }
}

class _DotPainter extends CustomPainter {
  const _DotPainter({required this.core});

  final bool core;

  @override
  void paint(Canvas canvas, Size size) {
    const haloScale = 1.025;
    const alpha = 0.575;
    final unit = size.width / 24;
    final center = size.center(Offset.zero);
    canvas
      ..drawCircle(
        center,
        6.5 * haloScale * unit,
        Paint()
          ..color = _glow.withValues(alpha: 0.6 * alpha)
          ..maskFilter = MaskFilter.blur(
            BlurStyle.normal,
            1.6 * haloScale * unit,
          ),
      )
      ..drawCircle(
        center,
        5.5 * unit,
        Paint()..color = _tube.withValues(alpha: alpha),
      );
    if (core) {
      final heart = Rect.fromCircle(center: center, radius: 4 * unit);
      canvas.drawCircle(
        center,
        4 * unit,
        Paint()
          ..shader = RadialGradient(
            colors: [
              _core.withValues(alpha: 0.95 * alpha),
              _core.withValues(alpha: 0),
            ],
          ).createShader(heart),
      );
    }
  }

  @override
  bool shouldRepaint(_DotPainter old) => old.core != core;
}

class WaitingSpinner extends StatefulWidget {
  const WaitingSpinner({super.key, this.size = 20});

  final double size;

  @override
  State<WaitingSpinner> createState() => _WaitingSpinnerState();
}

class _WaitingSpinnerState extends State<WaitingSpinner>
    with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _turn.stop();
    } else if (!_turn.isAnimating) {
      _turn.repeat();
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
    turns: _turn,
    child: Icon(
      LucideIcons.loaderCircle,
      size: widget.size,
      color: Catppuccin.of(context).overlay1,
    ),
  );
}
