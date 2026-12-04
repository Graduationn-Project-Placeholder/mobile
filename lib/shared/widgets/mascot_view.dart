import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:ecowatt/l10n/app_localizations.dart';

import '../../core/utils/mascot_state.dart';

class MascotView extends StatefulWidget {
  final MascotState state;

  const MascotView({super.key, required this.state});

  @override
  State<MascotView> createState() => _MascotViewState();
}

class _MascotViewState extends State<MascotView> with TickerProviderStateMixin {
  static const _deadFlashDuration = Duration(milliseconds: 1600);
  static const _crossfadeDuration = Duration(milliseconds: 250);
  static const _squishDuration = Duration(milliseconds: 300);
  static const _deadBoltFrames = [1.0, 0.15, 0.85, 0.2, 0.0];

  final _random = math.Random();
  late final AnimationController _motionController;
  late final AnimationController _squishController;
  late final Animation<double> _squish;
  bool _reduceMotion = false;
  bool _motionConfigured = false;

  @override
  void initState() {
    super.initState();
    _motionController = AnimationController(vsync: this);
    _motionController.addStatusListener(_onMotionStatusChanged);
    _squishController = AnimationController(
      vsync: this,
      duration: _squishDuration,
      value: 1,
    );
    _squish = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 0.94, end: 1.04),
        weight: 1,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 1.04, end: 1.0),
        weight: 1,
      ),
    ]).animate(
      CurvedAnimation(parent: _squishController, curve: Curves.easeInOut),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (!_motionConfigured || reduceMotion != _reduceMotion) {
      _reduceMotion = reduceMotion;
      _configureMotion();
    }
  }

  @override
  void didUpdateWidget(covariant MascotView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state != widget.state) {
      if (!_reduceMotion) _squishController.forward(from: 0);
      _configureMotion();
    }
  }

  void _configureMotion() {
    _motionConfigured = true;
    _motionController.stop();
    _motionController.value = 0;
    if (_reduceMotion) {
      _squishController
        ..stop()
        ..value = 1;
      return;
    }

    switch (widget.state) {
      case MascotState.normal:
        _motionController
          ..duration = const Duration(milliseconds: 2400)
          ..repeat(reverse: true);
        break;
      case MascotState.doingWell:
        _motionController
          ..duration = const Duration(milliseconds: 3000)
          ..repeat(reverse: true);
        break;
      case MascotState.usingTooMuch:
        _motionController
          ..duration = const Duration(milliseconds: 175)
          ..repeat(reverse: true);
        break;
      case MascotState.dead:
        _startDeadCycle();
        break;
    }
  }

  void _startDeadCycle() {
    final gapMilliseconds = 1200 + _random.nextInt(1201);
    _motionController
      ..duration = _deadFlashDuration + Duration(milliseconds: gapMilliseconds)
      ..forward(from: 0);
  }

  void _onMotionStatusChanged(AnimationStatus status) {
    if (status == AnimationStatus.completed &&
        widget.state == MascotState.dead &&
        !_reduceMotion) {
      _startDeadCycle();
    }
  }

  double _deadBoltOpacity(double elapsedMilliseconds) {
    if (elapsedMilliseconds >= _deadFlashDuration.inMilliseconds) return 0;
    final position =
        elapsedMilliseconds / _deadFlashDuration.inMilliseconds * 4;
    final frameIndex = position.floor().clamp(0, _deadBoltFrames.length - 2);
    final amount = position - frameIndex;
    return _deadBoltFrames[frameIndex] +
        (_deadBoltFrames[frameIndex + 1] - _deadBoltFrames[frameIndex]) *
            amount;
  }

  String _semanticLabel(AppLocalizations l10n) {
    return switch (widget.state) {
      MascotState.normal => l10n.mascotStateNormal,
      MascotState.doingWell => l10n.mascotStateDoingWell,
      MascotState.usingTooMuch => l10n.mascotStateUsingTooMuch,
      MascotState.dead => l10n.mascotStateDead,
    };
  }

  @override
  void dispose() {
    _motionController
      ..removeStatusListener(_onMotionStatusChanged)
      ..dispose();
    _squishController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Semantics(
      image: true,
      label: _semanticLabel(l10n),
      child: RepaintBoundary(
        child: AspectRatio(
          aspectRatio: 1,
          child: AnimatedBuilder(
            animation: Listenable.merge([_motionController, _squishController]),
            builder: (context, _) {
              final cycleDuration =
                  _motionController.duration?.inMilliseconds ?? 1;
              final elapsed = _motionController.value * cycleDuration;
              final boltOpacity =
                  _reduceMotion ? 0.35 : _deadBoltOpacity(elapsed);
              return Transform(
                alignment: Alignment.center,
                transform: Matrix4.diagonal3Values(1, _squish.value, 1),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final showDetails = constraints.biggest.shortestSide >= 48;
                    return AnimatedSwitcher(
                      duration:
                          _reduceMotion ? Duration.zero : _crossfadeDuration,
                      transitionBuilder: (child, animation) =>
                          FadeTransition(opacity: animation, child: child),
                      child: CustomPaint(
                        key: ValueKey(widget.state),
                        painter: _MascotPainter(
                          state: widget.state,
                          frame: _motionController.value,
                          deadBoltOpacity: boltOpacity,
                          showDetails: showDetails,
                        ),
                        child: const SizedBox.expand(),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _MascotPainter extends CustomPainter {
  static const _overalls = Color(0xFF3A6AA8);
  static const _highlight = Color(0xFF5C86BE);
  static const _skin = Color(0xFFEAB68F);
  static const _blush = Color(0xFFE3A57F);
  static const _hair = Color(0xFF2A2320);
  static const _hairHighlight = Color(0xFF403631);
  static const _strap = Color(0xFF30343A);
  static const _housing = Color(0xFFB8C2C0);
  static const _rim = Color(0xFF7E8B88);
  static const _amber = Color(0xFFFFC54A);
  static const _green = Color(0xFF3CCD82);
  static const _deadLens = Color(0xFF3A3F42);
  static const _white = Color(0xFFFFFFFF);
  static const _ink = Color(0xFF342A27);

  final MascotState state;
  final double frame;
  final double deadBoltOpacity;
  final bool showDetails;

  const _MascotPainter({
    required this.state,
    required this.frame,
    required this.deadBoltOpacity,
    required this.showDetails,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width, size.height);

    final glowColor = state == MascotState.doingWell ? _green : _amber;
    final glowScale = switch (state) {
      MascotState.normal || MascotState.doingWell => 0.75 + 0.25 * frame,
      MascotState.usingTooMuch => 1.0 + 0.18 * frame,
      MascotState.dead => 0.0,
    };

    if (state != MascotState.dead) {
      _drawGlow(canvas, glowColor, glowScale);
      if (state == MascotState.usingTooMuch) {
        _drawRays(canvas, glowColor, frame);
      }
    }

    _drawFace(canvas);
    _drawHair(canvas);
    _drawStrap(canvas);
    _drawOveralls(canvas);
    if (showDetails) _drawFaceExpression(canvas);
    _drawLamp(canvas, glowColor);

    if (showDetails) {
      _drawBolt(
        canvas,
        state == MascotState.doingWell ? _green : _white,
        state == MascotState.dead ? deadBoltOpacity : 1,
      );
    }

    canvas.restore();
  }

  void _drawGlow(Canvas canvas, Color color, double scale) {
    const center = Offset(0.5, 0.35);
    final radius = 0.25 * scale;
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: 0.52),
            color.withValues(alpha: 0.2),
            color.withValues(alpha: 0),
          ],
          stops: const [0, 0.42, 1],
        ).createShader(rect),
    );
  }

  void _drawRays(Canvas canvas, Color color, double pulse) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.8)
      ..strokeWidth = 0.006
      ..strokeCap = StrokeCap.round;
    const center = Offset(0.5, 0.35);
    for (var i = 0; i < 8; i++) {
      final angle = -math.pi / 2 + i * math.pi / 4;
      const inner = 0.105;
      final outer = inner + (0.045 + 0.025 * pulse);
      canvas.drawLine(
        center.translate(math.cos(angle) * inner, math.sin(angle) * inner),
        center.translate(math.cos(angle) * outer, math.sin(angle) * outer),
        paint,
      );
    }
  }

  void _drawFace(Canvas canvas) {
    canvas.drawCircle(
      const Offset(0.5, 0.51),
      0.34,
      Paint()..color = _skin,
    );
  }

  void _drawHair(Canvas canvas) {
    final base = Paint()..color = _hair;
    canvas.drawOval(
      const Rect.fromLTRB(0.17, 0.105, 0.83, 0.325),
      base,
    );

    for (var i = 0; i <= 9; i++) {
      final x = 0.205 + i * 0.065;
      final edgeDistance = (x - 0.5).abs() / 0.295;
      final y = 0.155 + edgeDistance * 0.035;
      canvas.drawCircle(Offset(x, y), 0.052, base);
    }
    for (var i = 0; i < 4; i++) {
      final y = 0.195 + i * 0.035;
      canvas.drawCircle(Offset(0.19, y), 0.05, base);
      canvas.drawCircle(Offset(0.81, y), 0.05, base);
    }

    final highlight = Paint()..color = _hairHighlight;
    for (final curl in const [
      Offset(0.34, 0.145),
      Offset(0.48, 0.125),
      Offset(0.63, 0.15),
      Offset(0.24, 0.205),
      Offset(0.75, 0.22),
    ]) {
      canvas.drawCircle(curl, 0.013, highlight);
    }
  }

  void _drawStrap(Canvas canvas) {
    final strapRect = RRect.fromRectAndRadius(
      const Rect.fromLTRB(0.15, 0.32, 0.85, 0.39),
      const Radius.circular(0.025),
    );
    canvas.drawRRect(strapRect, Paint()..color = _strap);
    canvas.drawLine(
      const Offset(0.19, 0.333),
      const Offset(0.81, 0.333),
      Paint()
        ..color = _highlight.withValues(alpha: 0.8)
        ..strokeWidth = 0.006
        ..strokeCap = StrokeCap.round,
    );
  }

  void _drawOveralls(Canvas canvas) {
    final overallPath = Path()
      ..moveTo(0.17, 0.655)
      ..quadraticBezierTo(0.5, 0.735, 0.83, 0.655)
      ..lineTo(0.82, 0.79)
      ..quadraticBezierTo(0.5, 0.885, 0.18, 0.79)
      ..close();
    canvas.drawPath(overallPath, Paint()..color = _overalls);

    final bib = RRect.fromRectAndRadius(
      const Rect.fromLTRB(0.375, 0.665, 0.625, 0.785),
      const Radius.circular(0.025),
    );
    canvas.drawRRect(
      bib,
      Paint()..color = const Color(0xFF315D96),
    );

    _drawBuckle(canvas, const Offset(0.365, 0.675));
    _drawBuckle(canvas, const Offset(0.635, 0.675));
  }

  void _drawBuckle(Canvas canvas, Offset center) {
    final rect = Rect.fromCenter(center: center, width: 0.065, height: 0.055);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(0.01)),
      Paint()..color = _highlight,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect.deflate(0.012),
        const Radius.circular(0.006),
      ),
      Paint()..color = _overalls,
    );
  }

  void _drawLamp(Canvas canvas, Color glowColor) {
    final housingRect = RRect.fromRectAndRadius(
      const Rect.fromLTRB(0.425, 0.295, 0.575, 0.405),
      const Radius.circular(0.035),
    );
    canvas.drawRRect(
      housingRect.shift(const Offset(0.008, 0.012)),
      Paint()..color = const Color(0x55000000),
    );
    canvas.drawRRect(housingRect, Paint()..color = _rim);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(0.434, 0.303, 0.566, 0.393),
        const Radius.circular(0.028),
      ),
      Paint()..color = _housing,
    );

    final lensColor = state == MascotState.dead ? _deadLens : glowColor;
    canvas.drawCircle(
      const Offset(0.5, 0.35),
      0.034,
      Paint()..color = _rim,
    );
    canvas.drawCircle(
      const Offset(0.5, 0.35),
      0.026,
      Paint()
        ..color = lensColor
        ..shader = state == MascotState.dead
            ? null
            : RadialGradient(
                colors: [_white.withValues(alpha: 0.95), lensColor],
                stops: const [0, 1],
              ).createShader(
                Rect.fromCircle(
                  center: const Offset(0.5, 0.35),
                  radius: 0.026,
                ),
              ),
    );
    canvas.drawArc(
      const Rect.fromLTRB(0.447, 0.308, 0.49, 0.325),
      math.pi,
      math.pi / 2,
      false,
      Paint()
        ..color = _white.withValues(alpha: 0.7)
        ..strokeWidth = 0.005
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );

    if (state == MascotState.dead) {
      final crack = Paint()
        ..color = const Color(0xFF202427)
        ..strokeWidth = 0.004
        ..strokeCap = StrokeCap.round;
      canvas.drawPath(
        Path()
          ..moveTo(0.493, 0.326)
          ..lineTo(0.502, 0.344)
          ..lineTo(0.493, 0.354)
          ..lineTo(0.506, 0.369),
        crack,
      );
      canvas.drawLine(
        const Offset(0.502, 0.344),
        const Offset(0.516, 0.339),
        crack,
      );
    }
  }

  void _drawFaceExpression(Canvas canvas) {
    canvas.drawOval(
      const Rect.fromLTRB(0.285, 0.565, 0.345, 0.59),
      Paint()..color = _blush.withValues(alpha: 0.7),
    );
    canvas.drawOval(
      const Rect.fromLTRB(0.655, 0.565, 0.715, 0.59),
      Paint()..color = _blush.withValues(alpha: 0.7),
    );

    final eyePaint = Paint()..color = _ink;
    final linePaint = Paint()
      ..color = _ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.007
      ..strokeCap = StrokeCap.round;

    switch (state) {
      case MascotState.normal:
        canvas.drawOval(
          const Rect.fromLTRB(0.375, 0.465, 0.408, 0.51),
          eyePaint,
        );
        canvas.drawOval(
          const Rect.fromLTRB(0.592, 0.465, 0.625, 0.51),
          eyePaint,
        );
        _drawSmile(canvas, linePaint, happy: true);
        break;
      case MascotState.doingWell:
        _drawClosedEye(canvas, linePaint, 0.39, happy: true);
        _drawClosedEye(canvas, linePaint, 0.61, happy: true);
        _drawSmile(canvas, linePaint, happy: true);
        break;
      case MascotState.usingTooMuch:
        canvas.drawOval(
          const Rect.fromLTRB(0.365, 0.455, 0.42, 0.515),
          Paint()..color = _white,
        );
        canvas.drawOval(
          const Rect.fromLTRB(0.58, 0.455, 0.635, 0.515),
          Paint()..color = _white,
        );
        canvas.drawOval(
          const Rect.fromLTRB(0.385, 0.473, 0.408, 0.51),
          eyePaint,
        );
        canvas.drawOval(
          const Rect.fromLTRB(0.592, 0.473, 0.615, 0.51),
          eyePaint,
        );
        canvas.drawLine(
          const Offset(0.36, 0.448),
          const Offset(0.42, 0.46),
          linePaint,
        );
        canvas.drawLine(
          const Offset(0.58, 0.46),
          const Offset(0.64, 0.448),
          linePaint,
        );
        canvas.drawOval(
          const Rect.fromLTRB(0.482, 0.56, 0.518, 0.598),
          eyePaint,
        );
        break;
      case MascotState.dead:
        _drawClosedEye(canvas, linePaint, 0.39, happy: false);
        _drawClosedEye(canvas, linePaint, 0.61, happy: false);
        _drawSmile(canvas, linePaint, happy: false);
        break;
    }
  }

  void _drawClosedEye(
    Canvas canvas,
    Paint paint,
    double centerX, {
    required bool happy,
  }) {
    final path = Path()
      ..moveTo(centerX - 0.034, 0.49)
      ..quadraticBezierTo(
        centerX,
        happy ? 0.522 : 0.47,
        centerX + 0.034,
        0.49,
      );
    canvas.drawPath(path, paint);
  }

  void _drawSmile(Canvas canvas, Paint paint, {required bool happy}) {
    final path = Path()
      ..moveTo(0.445, 0.56)
      ..quadraticBezierTo(
        0.5,
        happy ? 0.625 : 0.52,
        0.555,
        0.56,
      );
    canvas.drawPath(path, paint);
  }

  void _drawBolt(Canvas canvas, Color color, double opacity) {
    final bolt = Path()
      ..moveTo(0.516, 0.674)
      ..lineTo(0.474, 0.741)
      ..lineTo(0.498, 0.741)
      ..lineTo(0.484, 0.78)
      ..lineTo(0.531, 0.716)
      ..lineTo(0.506, 0.716)
      ..close();
    canvas.drawPath(
      bolt,
      Paint()..color = color.withValues(alpha: opacity),
    );
  }

  @override
  bool shouldRepaint(covariant _MascotPainter oldDelegate) {
    return state != oldDelegate.state ||
        frame != oldDelegate.frame ||
        deadBoltOpacity != oldDelegate.deadBoltOpacity ||
        showDetails != oldDelegate.showDetails;
  }
}
