import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:ecowatt/l10n/app_localizations.dart';

/// Visual style variants selectable in the EcoWatt mascot picker.
enum MascotStyle {
  /// Original round, chubby-cheeked design with side ears (Ninth Pass sketch).
  cuteClassic,

  /// v9 Cute Classic as a female character: identical v9 oval head & dome,
  /// plus a side ponytail with a mint tie, eyelashes and softer blush.
  cuteClassicFemale,

  /// Hybrid Headspace-inspired egg-blob design with a scalloped afro.
  headspaceModern,

  /// Hybrid Headspace-inspired egg-blob design with a bouncy high ponytail.
  headspacePonytail,

  /// Pure energy character: a plump, glowing lightning bolt with an expressive face.
  glowingSpark,
}

/// The 5 live energy and gamification states of the EcoWatt mascot.
enum MascotState {
  normal,
  saving,
  overuse,
  dead,
  reward,
}

/// Self-contained, 1:1 animated mascot widget supporting all five visual styles.
/// Zero external packages, Rive files, or image assets required.
class MascotView extends StatefulWidget {
  const MascotView({
    super.key,
    required this.state,
    this.style = MascotStyle.cuteClassic,
    this.semanticLabel,
    this.onTap,
    this.interactive = false,
    this.showBubble = false,
  });

  final MascotState state;
  final MascotStyle style;
  final String? semanticLabel;
  final VoidCallback? onTap;
  final bool interactive;
  final bool showBubble;

  @override
  State<MascotView> createState() => _MascotViewState();
}

class _MascotViewState extends State<MascotView> with TickerProviderStateMixin {
  static const _tapDuration = Duration(milliseconds: 500);

  late MascotState _previousState;
  late final AnimationController _loopController;
  late final AnimationController _transitionController;
  late final AnimationController _breathingController;
  late final AnimationController _zoomController;
  late final Animation<double> _squishY;
  late final Animation<double> _squishX;
  late final Animation<double> _zoomScale;

  final math.Random _random = math.Random();
  double _deadPauseSeconds = 1.8;
  Timer? _blinkTimer;
  Timer? _surpriseTimer;
  bool _isBlinking = false;
  bool _isWinking = false;
  bool _isSurprised = false;
  bool _reduceMotion = false;
  bool _interactiveMotionConfigured = false;

  @override
  void initState() {
    super.initState();
    _previousState = widget.state;

    _loopController = AnimationController(vsync: this);
    _transitionController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
      value: 1.0,
    );
    _breathingController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3500),
    );
    _zoomController = AnimationController(
      vsync: this,
      duration: _tapDuration,
    );

    // 300ms tactile squish curve: 1.0 -> 0.94 (90ms) -> 1.04 (210ms) -> 1.0 (300ms)
    _squishY = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 1.0, end: 0.94)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 30,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 0.94, end: 1.04)
            .chain(CurveTween(curve: Curves.easeInOutCubic)),
        weight: 40,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 1.04, end: 1.0)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 30,
      ),
    ]).animate(_transitionController);

    _squishX = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.03), weight: 30),
      TweenSequenceItem(tween: Tween(begin: 1.03, end: 0.98), weight: 40),
      TweenSequenceItem(tween: Tween(begin: 0.98, end: 1.0), weight: 30),
    ]).animate(_transitionController);

    _zoomScale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 1.0, end: 1.15)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 2,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 1.15, end: 1.0)
            .chain(CurveTween(curve: Curves.bounceOut)),
        weight: 3,
      ),
    ]).animate(_zoomController);

    _loopController.addStatusListener(_handleLoopStatus);
    _configureLoopForState(widget.state);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (!_interactiveMotionConfigured || reduceMotion != _reduceMotion) {
      _reduceMotion = reduceMotion;
      _configureInteractiveMotion();
    }
  }

  void _handleLoopStatus(AnimationStatus status) {
    if (widget.state == MascotState.dead &&
        status == AnimationStatus.completed) {
      // Randomize gap between 1.2s and 2.4s before repeating dead flicker
      _deadPauseSeconds = 1.2 + _random.nextDouble() * 1.2;
      _loopController.duration = Duration(
        milliseconds: ((1.6 + _deadPauseSeconds) * 1000).round(),
      );
      _loopController.forward(from: 0.0);
    }
  }

  void _configureLoopForState(MascotState state) {
    _loopController.stop();
    switch (state) {
      case MascotState.normal:
        _loopController.duration = const Duration(milliseconds: 3000);
        _loopController.repeat(reverse: true);
        break;
      case MascotState.saving:
        _loopController.duration = const Duration(milliseconds: 3000);
        _loopController.repeat(reverse: true);
        break;
      case MascotState.overuse:
        _loopController.duration = const Duration(milliseconds: 2000);
        _loopController.repeat(reverse: true);
        break;
      case MascotState.dead:
        _deadPauseSeconds = 1.2 + _random.nextDouble() * 1.2;
        _loopController.duration = Duration(
          milliseconds: ((1.6 + _deadPauseSeconds) * 1000).round(),
        );
        _loopController.forward(from: 0.0);
        break;
      case MascotState.reward:
        _loopController.duration = const Duration(milliseconds: 3000);
        _loopController.repeat(reverse: true);
        break;
    }
  }

  @override
  void didUpdateWidget(covariant MascotView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state != widget.state || oldWidget.style != widget.style) {
      _previousState = oldWidget.state;
      _configureLoopForState(widget.state);
      if (!MediaQuery.disableAnimationsOf(context)) {
        _transitionController.forward(from: 0.0);
      } else {
        _transitionController.value = 1.0;
      }
    }
    if (oldWidget.interactive != widget.interactive) {
      _configureInteractiveMotion();
    }
  }

  void _configureInteractiveMotion() {
    _interactiveMotionConfigured = true;
    _blinkTimer?.cancel();
    _blinkTimer = null;
    _surpriseTimer?.cancel();
    _surpriseTimer = null;

    if (!widget.interactive || _reduceMotion) {
      _breathingController
        ..stop()
        ..value = 0.0;
      _zoomController
        ..stop()
        ..value = 0.0;
      _isBlinking = false;
      _isWinking = false;
      _isSurprised = false;
      return;
    }

    _breathingController
      ..duration = const Duration(milliseconds: 3500)
      ..repeat(reverse: true);
    _zoomController
      ..stop()
      ..value = 0.0;
    _scheduleBlink();
  }

  void _scheduleBlink() {
    _blinkTimer?.cancel();
    if (!mounted || !widget.interactive || _reduceMotion) return;
    _blinkTimer = Timer(
      Duration(milliseconds: 3000 + _random.nextInt(3001)),
      () {
        _blinkTimer = null;
        if (!mounted || !widget.interactive || _reduceMotion) return;
        setState(() => _isBlinking = true);
        _blinkTimer = Timer(const Duration(milliseconds: 100), () {
          _blinkTimer = null;
          if (!mounted) return;
          setState(() => _isBlinking = false);
          _scheduleBlink();
        });
      },
    );
  }

  void _handleTap() {
    if (widget.interactive) {
      _surpriseTimer?.cancel();
      setState(() => _isSurprised = true);
      if (!_reduceMotion) _zoomController.forward(from: 0.0);
      _surpriseTimer = Timer(_tapDuration, () {
        if (mounted) setState(() => _isSurprised = false);
      });
    }
    widget.onTap?.call();
  }

  void _handleLongPressStart(LongPressStartDetails details) {
    setState(() => _isWinking = true);
  }

  void _handleLongPressEnd(LongPressEndDetails details) {
    setState(() => _isWinking = false);
  }

  @override
  void dispose() {
    _blinkTimer?.cancel();
    _surpriseTimer?.cancel();
    _loopController.removeStatusListener(_handleLoopStatus);
    _loopController.dispose();
    _transitionController.dispose();
    _breathingController.dispose();
    _zoomController.dispose();
    super.dispose();
  }

  String _semanticLabel(MascotState state) {
    final l10n = AppLocalizations.of(context)!;
    return switch (state) {
      MascotState.normal => l10n.mascotStateNormal,
      MascotState.saving => l10n.mascotStateDoingWell,
      MascotState.overuse => l10n.mascotStateUsingTooMuch,
      MascotState.dead => l10n.mascotStateDead,
      MascotState.reward => l10n.mascotStateReward,
    };
  }

  String _bubbleMessage(MascotState state) {
    final l10n = AppLocalizations.of(context)!;
    return switch (state) {
      MascotState.normal => l10n.mascotBubbleNormal,
      MascotState.saving => l10n.mascotBubbleDoingWell,
      MascotState.overuse => l10n.mascotBubbleUsingTooMuch,
      MascotState.dead => l10n.mascotBubbleDead,
      MascotState.reward => l10n.mascotBubbleReward,
    };
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final stateLabel = widget.semanticLabel ?? _semanticLabel(widget.state);
    final bubbleMessage = _bubbleMessage(widget.state);
    if (reduceMotion && _loopController.isAnimating) {
      _loopController.stop();
    } else if (!reduceMotion && !_loopController.isAnimating) {
      _configureLoopForState(widget.state);
    }

    return Semantics(
      label: widget.showBubble ? '$stateLabel. $bubbleMessage' : stateLabel,
      image: true,
      button: widget.interactive || widget.onTap != null,
      child: RepaintBoundary(
        child: AspectRatio(
          aspectRatio: 1.0,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isCompact = constraints.maxWidth < 48.0;
              return GestureDetector(
                onTap: widget.interactive || widget.onTap != null
                    ? _handleTap
                    : null,
                onLongPressStart:
                    widget.interactive ? _handleLongPressStart : null,
                onLongPressEnd: widget.interactive ? _handleLongPressEnd : null,
                behavior: HitTestBehavior.opaque,
                child: AnimatedBuilder(
                  animation: Listenable.merge([
                    _loopController,
                    _transitionController,
                    _breathingController,
                    _zoomController,
                  ]),
                  builder: (context, _) {
                    final fadeT = reduceMotion
                        ? 1.0
                        : (_transitionController.value * (300 / 250))
                            .clamp(0.0, 1.0);
                    final interactiveScale = widget.interactive && !reduceMotion
                        ? _zoomScale.value
                        : 1.0;
                    final faceExpression = _isSurprised
                        ? _MascotFaceExpression.surprised
                        : _isWinking
                            ? _MascotFaceExpression.winking
                            : _isBlinking &&
                                    (widget.state == MascotState.normal ||
                                        widget.state == MascotState.overuse)
                                ? _MascotFaceExpression.blinking
                                : null;

                    return Transform(
                      alignment: Alignment.bottomCenter,
                      transform: Matrix4.diagonal3Values(
                        interactiveScale *
                            (reduceMotion ? 1.0 : _squishX.value),
                        interactiveScale *
                            (reduceMotion ? 1.0 : _squishY.value),
                        1.0,
                      ),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _UnifiedEcoWattPainter(
                                style: widget.style,
                                currentState: widget.state,
                                previousState: _previousState,
                                transitionProgress: fadeT,
                                loopValue:
                                    reduceMotion ? 0.5 : _loopController.value,
                                deadPauseSeconds: _deadPauseSeconds,
                                isCompact: isCompact,
                              ),
                              child: const SizedBox.expand(),
                            ),
                          ),
                          if (faceExpression != null)
                            Positioned.fill(
                              child: IgnorePointer(
                                child: _MascotFaceOverlay(
                                  key: ValueKey(
                                    'mascot-expression-${faceExpression.name}',
                                  ),
                                  style: widget.style,
                                  state: widget.state,
                                  expression: faceExpression,
                                ),
                              ),
                            ),
                          if (widget.showBubble)
                            Positioned(
                              top: -48,
                              left: -12,
                              right: -12,
                              child: Material(
                                color: Theme.of(context).colorScheme.surface,
                                elevation: 3,
                                shadowColor:
                                    Colors.black.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(14),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  child: Text(
                                    bubbleMessage,
                                    textAlign: TextAlign.center,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurface,
                                          fontWeight: FontWeight.w500,
                                        ),
                                  ),
                                ),
                              ),
                            ),
                        ],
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

enum _MascotFaceExpression { blinking, winking, surprised }

class _MascotFaceOverlay extends StatelessWidget {
  const _MascotFaceOverlay({
    super.key,
    required this.style,
    required this.state,
    required this.expression,
  });

  final MascotStyle style;
  final MascotState state;
  final _MascotFaceExpression expression;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = constraints.maxWidth / 152;
        final isClassic = style == MascotStyle.cuteClassic ||
            style == MascotStyle.cuteClassicFemale;
        final eyeY = isClassic ? 47.44 : 47.0;
        final leftEyeX = isClassic ? 32.9 : 34.0;
        final rightEyeX = isClassic ? 66.9 : 66.0;
        final faceColor = _faceColor();
        const ink = Color(0xFF302826);

        Positioned oval(
          Offset center,
          double width,
          double height,
          Color color,
        ) {
          return Positioned.fromRect(
            rect: Rect.fromLTWH(
              (26 + center.dx - width / 2) * scale,
              (26 + center.dy - height / 2) * scale,
              width * scale,
              height * scale,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
          );
        }

        Positioned line(Offset center, double width, Color color,
            {double angle = 0}) {
          return Positioned.fromRect(
            rect: Rect.fromLTWH(
              (26 + center.dx - width / 2) * scale,
              (26 + center.dy - 1) * scale,
              width * scale,
              2 * scale,
            ),
            child: Transform.rotate(
              angle: angle,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(scale),
                ),
              ),
            ),
          );
        }

        final children = <Widget>[
          oval(Offset(leftEyeX, eyeY), 14, 16, faceColor),
          oval(Offset(rightEyeX, eyeY), 14, 16, faceColor),
        ];

        switch (expression) {
          case _MascotFaceExpression.blinking:
            children
              ..add(line(Offset(leftEyeX, eyeY + 1), 10, ink))
              ..add(line(Offset(rightEyeX, eyeY + 1), 10, ink));
            break;
          case _MascotFaceExpression.winking:
            children
              ..add(oval(Offset(leftEyeX, eyeY), 7.5, 9, ink))
              ..add(oval(
                Offset(leftEyeX - 0.8, eyeY - 1.8),
                1.8,
                2.1,
                Colors.white,
              ))
              ..add(line(Offset(rightEyeX, eyeY + 1), 10, ink))
              ..add(oval(const Offset(50, 62), 23, 16, faceColor))
              ..add(line(const Offset(50, 62), 14, ink, angle: 0.12));
            break;
          case _MascotFaceExpression.surprised:
            children
              ..add(oval(Offset(leftEyeX, eyeY), 12, 14, Colors.white))
              ..add(oval(Offset(rightEyeX, eyeY), 12, 14, Colors.white))
              ..add(oval(Offset(leftEyeX, eyeY), 5, 6, ink))
              ..add(oval(Offset(rightEyeX, eyeY), 5, 6, ink))
              ..add(oval(
                Offset(leftEyeX - 1.5, eyeY - 2),
                1.5,
                1.8,
                Colors.white,
              ))
              ..add(oval(
                Offset(rightEyeX - 1.5, eyeY - 2),
                1.5,
                1.8,
                Colors.white,
              ))
              ..add(oval(const Offset(50, 61.5), 7.5, 9, ink));
            break;
        }

        return Stack(
          fit: StackFit.expand,
          children: children,
        );
      },
    );
  }

  Color _faceColor() {
    if (style != MascotStyle.glowingSpark) {
      return const Color(0xFFEAB68F);
    }
    return switch (state) {
      MascotState.normal => const Color(0xFFF5B036),
      MascotState.saving => const Color(0xFF3CCD82),
      MascotState.overuse => const Color(0xFFFFB838),
      MascotState.dead => const Color(0xFF353A3E),
      MascotState.reward =>
        Color.lerp(const Color(0xFFFFC54A), const Color(0xFF3CCD82), 0.5)!,
    };
  }
}

class _UnifiedEcoWattPainter extends CustomPainter {
  _UnifiedEcoWattPainter({
    required this.style,
    required this.currentState,
    required this.previousState,
    required this.transitionProgress,
    required this.loopValue,
    required this.deadPauseSeconds,
    required this.isCompact,
  });

  final MascotStyle style;
  final MascotState currentState;
  final MascotState previousState;
  final double transitionProgress;
  final double loopValue;
  final double deadPauseSeconds;
  final bool isCompact;

  static const Color _overallsBlue = Color(0xFF3A6AA8);
  static const Color _overallsSeam = Color(0xFF2B5286);
  static const Color _buckleBlue = Color(0xFF5C86BE);
  static const Color _skinTone = Color(0xFFEAB68F);
  static const Color _blushTone = Color(0xFFE3A57F);
  static const Color _hairColor = Color(0xFF302826);
  static const Color _lampStrap = Color(0xFF30343A);
  static const Color _lampHousing = Color(0xFFB8C2C0);
  static const Color _lampRim = Color(0xFF7E8B88);
  static const Color _glowAmber = Color(0xFFFFC54A);
  static const Color _glowGreen = Color(0xFF3CCD82);
  static const Color _lensDead = Color(0xFF3A3F42);
  static const Color _boltWhite = Color(0xFFFFFFFF);
  static const Color _tieShade = Color(0xFF2FA96B);

  // ---- Lamp bloom (all human styles; spark has no lamp) ----
  // Every size is a multiple of the lens radius (lensR: 7.9 classic, 7.2 modern).
  static const double _bloomGlowK = 2.4; // tight glow radius = lensR * 2.4
  static const double _bloomCoreK = 0.93; // lens core radius  = lensR * 0.93
  static const double _bloomStrapK =
      4.6; // strap spill radius = lensR * 4.6 (squashed to 0.34 tall)
  static const double _bloomStrapSquash = 0.34;
  static const double _bloomCheekK =
      3.4; // cheek spill radius = lensR * 3.4 (stretched to 1.25 tall)
  static const double _bloomCheekStretch = 1.25;
  static const double _bloomCheekDropK =
      1.9; // cheek spill centre sits lensR * 1.9 below lens centre
  static const double _bloomOveruseScale = 1.25;
  static const double _bloomRewardScale = 1.15;
  static const double _flickerDepth =
      0.2; // overuse shimmer: multiplier 0.8..1.0
  static const double _flickerFreq = 37.0; // radians per unit of loopValue

  bool get _isClassic => style == MascotStyle.cuteClassic;
  bool get _isClassicFemale => style == MascotStyle.cuteClassicFemale;
  bool get _isAnyClassic => _isClassic || _isClassicFemale;
  bool get _isPonytail => style == MascotStyle.headspacePonytail;
  bool get _isSpark => style == MascotStyle.glowingSpark;

  @override
  void paint(Canvas canvas, Size size) {
    // 152x152 safe area (-26..126) around the 100x100 core
    final scale = size.width / 152.0;
    canvas.save();
    canvas.scale(scale, scale);
    canvas.translate(26.0, 26.0);

    // Branch to non-human Glowing Spark character
    if (_isSpark) {
      _paintGlowingSparkMascot(canvas);
      canvas.restore();
      return;
    }

    // 1. Ambient Glow, Rays & Sparkles (Behind Head & Hair)
    _paintAmbientEffects(canvas);

    // 1b. Soft Ground Shadow (Classic styles)
    if (_isAnyClassic) {
      _paintClassicGroundShadow(canvas);
    }

    // 2. Modern Ponytail Back Puff & Hair Tie (Behind Head Contour)
    if (_isPonytail) {
      _paintPonytailBackPuff(canvas);
    }

    // 2b. Female Classic Side Ponytail (Behind Head Contour)
    if (_isClassicFemale) {
      _paintFemalePonytail(canvas);
    }

    // 3. Cute Side Ears (Classic styles only)
    if (_isAnyClassic) {
      final earPaint = Paint()..color = _skinTone;
      canvas.drawCircle(const Offset(0.5, 55.3), 4.5, earPaint);
      canvas.drawCircle(const Offset(99.5, 55.3), 4.5, earPaint);
    }

    // 4. Head Silhouette & Top Hair
    final headPath = _buildHeadPath();
    canvas.drawPath(headPath, Paint()..color = _skinTone);
    canvas.drawPath(_buildTopHairPath(), Paint()..color = _hairColor);

    // 5. Clipped Overalls, Straps & Bolt
    canvas.save();
    canvas.clipPath(headPath);

    if (_isAnyClassic) {
      _paintClassicOveralls(canvas);
    } else {
      _paintModernOveralls(canvas);
    }

    if (!isCompact) {
      _paintBolt(canvas);
    }

    if (!_isAnyClassic) {
      // Modern styles: headlamp strap clipped to the head (y: 22..33)
      canvas.drawRect(
        const Rect.fromLTWH(-4, 22, 108, 11),
        Paint()..color = _lampStrap,
      );
    }
    canvas.restore();

    // 5b. Classic styles: flat strap clipped to the head silhouette
    if (_isAnyClassic) {
      canvas.save();
      canvas.clipPath(_buildHeadPath());
      canvas.drawRect(
        const Rect.fromLTWH(-6, 22.35, 112, 9.97),
        Paint()..color = _lampStrap,
      );
      canvas.restore();

      if (!isCompact) {
        _paintClassicRays(canvas);
      }
    }

    // 6. Facial Expression (Hidden below 48dp)
    if (!isCompact) {
      _paintBlush(canvas);
      _paintBlendedFace(canvas);
    }

    // 6b. Body glow: opacity breathes, nothing moves. Hair is excluded.
    final (_, _, bodyGlowColor, bodyGlowAlpha) = _lightProfile();
    _paintBodyGlow(canvas, headPath, const Offset(50, 45), 70.0, bodyGlowColor,
        bodyGlowAlpha,
        exclude: _buildTopHairPath());

    // 7. 3D Headlamp Assembly
    _paintHeadlamp(canvas);

    canvas.restore();
  }

  // ---------------------------------------------------------------------------
  // STYLE 5: GLOWING SPARK (⚡) MASCOT RENDERER
  // ---------------------------------------------------------------------------
  void _paintGlowingSparkMascot(Canvas canvas) {
    final eased = Curves.easeInOut.transform(loopValue);
    const center = Offset(50, 50);

    // Plump, rounded-corner lightning bolt silhouette (100x100 core)
    final boltPath = Path()
      ..moveTo(43, 6)
      ..quadraticBezierTo(45, 2, 50, 2)
      ..lineTo(68, 2)
      ..quadraticBezierTo(73, 2, 71, 7)
      ..lineTo(59, 36)
      ..lineTo(75, 36)
      ..quadraticBezierTo(81, 36, 77, 42)
      ..lineTo(41, 95)
      ..quadraticBezierTo(37, 100, 35, 94)
      ..lineTo(43, 58)
      ..lineTo(26, 58)
      ..quadraticBezierTo(20, 58, 22, 52)
      ..close();

    // 1. State Colors & Ambient Halo
    List<Color> bodyColors;
    Color rimColor;
    Color glowColor;
    double glowOpacity = 0.0;
    double glowRadius = 62.0;

    switch (currentState) {
      case MascotState.normal:
        bodyColors = const [Color(0xFFFFD369), Color(0xFFF5B036)];
        rimColor = const Color(0xFFE09624);
        glowColor = _glowAmber;
        glowOpacity = lerpDouble(0.65, 0.95, eased)!;
        break;
      case MascotState.saving:
        bodyColors = const [Color(0xFF6EE7A8), Color(0xFF3CCD82)];
        rimColor = const Color(0xFF28A866);
        glowColor = _glowGreen;
        glowOpacity = lerpDouble(0.65, 0.95, eased)!;
        break;
      case MascotState.overuse:
        bodyColors = const [Color(0xFFFF9824), Color(0xFFFFB838)];
        rimColor = const Color(0xFFE67712);
        glowColor = const Color(0xFFFF9F2E);
        glowOpacity = 0.95;
        glowRadius = 64.0 * lerpDouble(1.0, 1.15, eased)!;
        break;
      case MascotState.dead:
        bodyColors = const [Color(0xFF454B4F), Color(0xFF353A3E)];
        rimColor = const Color(0xFF262A2D);
        glowColor = Colors.transparent;
        glowOpacity = 0.0;
        break;
      case MascotState.reward:
        bodyColors = const [Color(0xFFFFC54A), Color(0xFF3CCD82)];
        rimColor = const Color(0xFF38B878);
        glowColor = Color.lerp(_glowAmber, _glowGreen, eased)!;
        glowOpacity = 0.95;
        glowRadius = 66.0 * lerpDouble(1.0, 1.14, eased)!;
        break;
    }

    if (transitionProgress < 1.0 && previousState == MascotState.dead) {
      glowOpacity *= transitionProgress;
    } else if (currentState == MascotState.dead && transitionProgress < 1.0) {
      glowColor = previousState == MascotState.saving ? _glowGreen : _glowAmber;
      glowOpacity = 0.80 * (1.0 - transitionProgress);
    }

    if (glowOpacity > 0.01) {
      canvas.drawCircle(
        center,
        glowRadius,
        Paint()
          ..shader = RadialGradient(
            colors: [
              glowColor.withValues(alpha: 0.75 * glowOpacity),
              glowColor.withValues(alpha: 0.28 * glowOpacity),
              glowColor.withValues(alpha: 0.0),
            ],
            stops: const [0.15, 0.55, 1.0],
          ).createShader(Rect.fromCircle(center: center, radius: glowRadius)),
      );
    }

    // 2. Bolt Body Gradient & Soft Outer Rim
    final bodyPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: bodyColors,
      ).createShader(const Rect.fromLTWH(20, 2, 60, 98));
    canvas.drawPath(boltPath, bodyPaint);

    canvas.drawPath(
      boltPath,
      Paint()
        ..color = rimColor.withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeJoin = StrokeJoin.round,
    );

    // 2b. Body glow, opacity only (spark has no lamp, so no lamp bloom)
    _paintBodyGlow(canvas, boltPath, const Offset(50, 48), 52.0,
        Color.lerp(glowColor, Colors.white, 0.35)!, _lightProfile().$4);

    // 3. Glossy Specular Highlight (Lit States) vs Cracks & Ash (Dead State)
    if (currentState != MascotState.dead) {
      final glossPath = Path()
        ..moveTo(45, 9)
        ..lineTo(31, 47);
      canvas.drawPath(
        glossPath,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.2
          ..strokeCap = StrokeCap.round,
      );
    } else {
      final crackPaint = Paint()
        ..color = const Color(0xFF23272A)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round;
      canvas.drawPath(
        Path()
          ..moveTo(54, 4)
          ..lineTo(49, 16)
          ..lineTo(55, 23)
          ..lineTo(47, 32)
          ..moveTo(49, 16)
          ..lineTo(41, 20)
          ..moveTo(52, 66)
          ..lineTo(46, 75)
          ..lineTo(50, 82),
        crackPaint,
      );

      // Floating dark ash flecks around the unlit bolt
      final ashPaint = Paint()..color = const Color(0xFF454B4F);
      canvas.drawCircle(const Offset(78, 22), 2.2, ashPaint);
      canvas.drawCircle(const Offset(84, 30), 1.5, ashPaint);
      canvas.drawCircle(const Offset(24, 68), 2.0, ashPaint);
      canvas.drawCircle(const Offset(66, 72), 1.8, ashPaint);
    }

    // 4. Overuse Jagged Electric Arcs, Reward Sparkles & Static Dots
    if (currentState == MascotState.overuse) {
      final arcAlpha = lerpDouble(0.45, 0.95, eased)!;
      final arcPaint = Paint()
        ..color = const Color(0xFFFF9824).withValues(alpha: arcAlpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

      canvas.drawPath(
        Path()
          ..moveTo(35, 16)
          ..lineTo(24, 10)
          ..lineTo(27, 20)
          ..lineTo(16, 18),
        arcPaint,
      );
      canvas.drawPath(
        Path()
          ..moveTo(69, 22)
          ..lineTo(79, 14)
          ..lineTo(76, 25)
          ..lineTo(88, 22),
        arcPaint,
      );
      canvas.drawPath(
        Path()
          ..moveTo(36, 68)
          ..lineTo(24, 65)
          ..lineTo(28, 75)
          ..lineTo(18, 77),
        arcPaint,
      );
      canvas.drawPath(
        Path()
          ..moveTo(60, 72)
          ..lineTo(71, 78)
          ..lineTo(66, 86)
          ..lineTo(76, 90),
        arcPaint,
      );
    } else if (currentState == MascotState.reward) {
      _paintSparkle(
          canvas, const Offset(22, 16), 5.5 * (0.7 + 0.4 * eased), _glowAmber);
      _paintSparkle(
          canvas, const Offset(82, 22), 6.0 * (1.1 - 0.4 * eased), _glowGreen);
      _paintSparkle(
          canvas, const Offset(24, 78), 5.0 * (1.1 - 0.3 * eased), _glowGreen);
      _paintSparkle(
          canvas, const Offset(76, 74), 5.5 * (0.7 + 0.3 * eased), _glowAmber);
    } else if (currentState == MascotState.normal ||
        currentState == MascotState.saving) {
      final dotColor =
          (currentState == MascotState.saving ? _glowGreen : _glowAmber)
              .withValues(alpha: lerpDouble(0.4, 0.85, eased)!);
      final dotPaint = Paint()..color = dotColor;
      canvas.drawCircle(const Offset(24, 24), 2.0, dotPaint);
      canvas.drawCircle(const Offset(80, 26), 1.8, dotPaint);
      canvas.drawCircle(const Offset(26, 74), 1.8, dotPaint);
      canvas.drawCircle(const Offset(68, 70), 2.2, dotPaint);
    }

    // 5. Expressive Face Centered on Bolt Midsection (Hidden < 48dp)
    if (!isCompact) {
      final blushAlpha = currentState == MascotState.dead ? 0.25 : 0.65;
      final blushPaint = Paint()
        ..color = const Color(0xFFE87A64).withValues(alpha: blushAlpha);
      canvas.drawOval(
          Rect.fromCenter(center: const Offset(34, 51), width: 9, height: 5),
          blushPaint);
      canvas.drawOval(
          Rect.fromCenter(center: const Offset(66, 51), width: 9, height: 5),
          blushPaint);

      canvas.save();
      canvas.translate(0, -1.5);
      _paintBlendedFace(canvas);
      canvas.restore();
    }
  }

  // ---------------------------------------------------------------------------
  // HUMAN VARIANTS (CLASSIC, CLASSIC FEMALE, MODERN AFRO, MODERN PONYTAIL)
  // ---------------------------------------------------------------------------

  void _paintClassicGroundShadow(Canvas canvas) {
    const shadowCenter = Offset(50, 101.5);
    final shadowRect =
        Rect.fromCenter(center: shadowCenter, width: 88, height: 19);
    final gradient = RadialGradient(
      colors: [
        const Color(0xFF2A2320).withValues(alpha: 0.17),
        const Color(0xFF2A2320).withValues(alpha: 0.09),
        const Color(0xFF2A2320).withValues(alpha: 0.0),
      ],
      stops: const [0.0, 0.60, 1.0],
    );
    canvas.drawOval(
      shadowRect,
      Paint()..shader = gradient.createShader(shadowRect),
    );
  }

  Path _buildHeadPath() {
    if (_isAnyClassic) {
      return Path()
        ..addOval(Rect.fromCenter(
            center: const Offset(50, 49.8), width: 101, height: 96.8));
    }
    return Path()
      ..moveTo(50, 2)
      ..cubicTo(79, 2, 100, 25, 100, 54)
      ..cubicTo(100, 83, 79, 102, 50, 102)
      ..cubicTo(21, 102, 0, 83, 0, 54)
      ..cubicTo(0, 25, 21, 2, 50, 2)
      ..close();
  }

  Path _buildTopHairPath() {
    if (_isAnyClassic) {
      // 122-point traced v9 afro silhouette
      return Path()
        ..moveTo(-1.35, 29.11)
        ..lineTo(1.65, 26.17)
        ..lineTo(1.98, 26.08)
        ..lineTo(3.31, 25.09)
        ..lineTo(3.64, 20.43)
        ..lineTo(3.97, 19.11)
        ..lineTo(5.30, 16.43)
        ..lineTo(7.96, 13.87)
        ..lineTo(8.29, 13.78)
        ..lineTo(8.96, 13.21)
        ..lineTo(9.95, 12.80)
        ..lineTo(10.29, 8.14)
        ..lineTo(10.62, 7.14)
        ..lineTo(11.62, 5.16)
        ..lineTo(11.95, 4.90)
        ..lineTo(12.28, 4.14)
        ..lineTo(15.60, 0.91)
        ..lineTo(15.94, 0.82)
        ..lineTo(16.93, -0.08)
        ..lineTo(17.26, -0.18)
        ..lineTo(17.93, -0.75)
        ..lineTo(18.93, -1.16)
        ..lineTo(19.26, -1.41)
        ..lineTo(19.59, -1.43)
        ..lineTo(19.92, -1.75)
        ..lineTo(20.26, -1.77)
        ..lineTo(20.59, -2.08)
        ..lineTo(20.92, -2.10)
        ..lineTo(21.25, -2.41)
        ..lineTo(21.59, -2.43)
        ..lineTo(21.92, -2.74)
        ..lineTo(22.25, -2.76)
        ..lineTo(22.58, -3.07)
        ..lineTo(22.91, -3.10)
        ..lineTo(23.25, -3.41)
        ..lineTo(23.91, -3.41)
        ..lineTo(24.24, -3.74)
        ..lineTo(24.58, -3.77)
        ..lineTo(24.91, -4.08)
        ..lineTo(25.57, -4.08)
        ..lineTo(25.91, -4.41)
        ..lineTo(26.57, -4.41)
        ..lineTo(26.90, -4.74)
        ..lineTo(27.57, -4.74)
        ..lineTo(27.90, -5.07)
        ..lineTo(28.90, -5.07)
        ..lineTo(29.23, -5.40)
        ..lineTo(29.89, -5.40)
        ..lineTo(30.23, -5.74)
        ..lineTo(31.22, -5.73)
        ..lineTo(31.56, -6.07)
        ..lineTo(32.88, -6.07)
        ..lineTo(33.22, -6.41)
        ..lineTo(34.21, -6.40)
        ..lineTo(34.55, -6.73)
        ..lineTo(36.21, -6.73)
        ..lineTo(36.54, -7.07)
        ..lineTo(38.53, -7.06)
        ..lineTo(38.87, -7.41)
        ..lineTo(41.19, -7.40)
        ..lineTo(41.53, -7.73)
        ..lineTo(45.85, -7.73)
        ..lineTo(46.18, -8.06)
        ..lineTo(46.51, -8.08)
        ..lineTo(53.49, -8.07)
        ..lineTo(53.82, -7.73)
        ..lineTo(58.14, -7.74)
        ..lineTo(58.47, -7.40)
        ..lineTo(61.13, -7.40)
        ..lineTo(61.47, -7.06)
        ..lineTo(63.13, -7.08)
        ..lineTo(63.46, -6.73)
        ..lineTo(65.12, -6.75)
        ..lineTo(65.45, -6.40)
        ..lineTo(66.78, -6.40)
        ..lineTo(67.12, -6.07)
        ..lineTo(68.11, -6.08)
        ..lineTo(68.44, -5.73)
        ..lineTo(69.44, -5.75)
        ..lineTo(69.77, -5.40)
        ..lineTo(70.77, -5.40)
        ..lineTo(71.10, -5.07)
        ..lineTo(71.77, -5.07)
        ..lineTo(72.10, -4.74)
        ..lineTo(72.77, -4.74)
        ..lineTo(73.10, -4.40)
        ..lineTo(73.76, -4.40)
        ..lineTo(74.09, -4.07)
        ..lineTo(74.76, -4.07)
        ..lineTo(75.09, -3.74)
        ..lineTo(75.76, -3.74)
        ..lineTo(76.09, -3.43)
        ..lineTo(76.42, -3.41)
        ..lineTo(76.75, -3.08)
        ..lineTo(77.42, -3.08)
        ..lineTo(77.75, -2.82)
        ..lineTo(80.74, -1.41)
        ..lineTo(81.41, -0.76)
        ..lineTo(81.74, -0.75)
        ..lineTo(82.40, -0.42)
        ..lineTo(83.07, 0.15)
        ..lineTo(83.40, 0.25)
        ..lineTo(84.06, 0.91)
        ..lineTo(85.06, 1.49)
        ..lineTo(87.06, 3.48)
        ..lineTo(87.39, 4.24)
        ..lineTo(88.05, 4.80)
        ..lineTo(89.05, 6.87)
        ..lineTo(89.38, 7.86)
        ..lineTo(89.71, 9.20)
        ..lineTo(90.05, 12.80)
        ..lineTo(90.38, 13.13)
        ..lineTo(90.71, 13.21)
        ..lineTo(91.38, 13.78)
        ..lineTo(91.71, 13.87)
        ..lineTo(94.37, 16.43)
        ..lineTo(95.70, 19.11)
        ..lineTo(96.03, 20.43)
        ..lineTo(96.36, 25.09)
        ..lineTo(97.69, 26.08)
        ..lineTo(98.02, 26.17)
        ..lineTo(101.01, 29.11)
        ..close();
    }

    if (_isPonytail) {
      return Path()
        ..moveTo(-4, 29)
        ..quadraticBezierTo(1, 25, 4, 21)
        ..cubicTo(12, 4, 32, -1, 50, -1)
        ..cubicTo(68, -1, 88, 4, 96, 21)
        ..quadraticBezierTo(99, 25, 104, 29)
        ..quadraticBezierTo(96, 31, 91, 26)
        ..lineTo(9, 26)
        ..quadraticBezierTo(4, 31, -4, 29)
        ..close();
    }

    return Path()
      ..moveTo(-1, 27)
      ..cubicTo(-5, 18, 2, 7, 13, 8)
      ..cubicTo(17, -2, 31, -5, 40, 2)
      ..cubicTo(46, -4, 54, -4, 60, 2)
      ..cubicTo(69, -5, 83, -2, 87, 8)
      ..cubicTo(98, 7, 105, 18, 101, 27)
      ..close();
  }

  void _paintFemalePonytail(Canvas canvas) {
    final hairPaint = Paint()..color = _hairColor;
    canvas.drawCircle(const Offset(64, -9.5), 11, hairPaint);
    canvas.drawCircle(const Offset(75, -3), 7, hairPaint);
    final tailPath = Path()
      ..moveTo(73, -9.5)
      ..cubicTo(90, -5, 102, 12, 105, 32)
      ..cubicTo(107, 50, 103, 66, 96, 76)
      ..cubicTo(93, 80, 90, 82, 87, 84);
    canvas.drawPath(
      tailPath,
      Paint()
        ..color = _hairColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 13.5
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(const Offset(104, 26), 6.5, hairPaint);
    canvas.drawCircle(const Offset(106, 44), 7, hairPaint);
    canvas.drawCircle(const Offset(102, 60), 6.5, hairPaint);
    canvas.drawCircle(const Offset(94, 74), 6, hairPaint);
    canvas.drawCircle(const Offset(88, 82), 5, hairPaint);

    canvas.save();
    canvas.translate(78, -8);
    canvas.rotate(-52 * math.pi / 180.0);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-6.75, -3.5, 13.5, 7),
        const Radius.circular(3.4),
      ),
      Paint()..color = _glowGreen,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-6.75, -3.5, 13.5, 2.4),
        const Radius.circular(1.2),
      ),
      Paint()..color = _tieShade,
    );
    canvas.restore();
  }

  void _paintPonytailBackPuff(Canvas canvas) {
    final hairPaint = Paint()..color = _hairColor;
    final tiePaint = Paint()..color = _lampStrap;

    final puffPath = Path()
      ..moveTo(41, -3)
      ..cubicTo(35, -14, 47, -24, 59, -21)
      ..cubicTo(71, -26, 86, -19, 87, -7)
      ..cubicTo(96, -2, 97, 11, 87, 17)
      ..cubicTo(83, 24, 71, 24, 65, 17)
      ..close();
    canvas.drawPath(puffPath, hairPaint);

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(39, -6, 22, 7),
        const Radius.circular(3.5),
      ),
      tiePaint,
    );
  }

  void _paintClassicOveralls(Canvas canvas) {
    final bibPaint = Paint()..color = _overallsBlue;
    if (!isCompact) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(21.6, 61.6, 7, 10), const Radius.circular(3.4)),
        bibPaint,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(71.4, 61.6, 7, 10), const Radius.circular(3.4)),
        bibPaint,
      );
    }

    canvas.drawRect(const Rect.fromLTWH(-2, 69.5, 104, 36), bibPaint);

    canvas.drawLine(
      const Offset(1.3, 69.5),
      const Offset(98.7, 69.5),
      Paint()
        ..color = _overallsSeam
        ..strokeWidth = 1.2,
    );
  }

  void _paintModernOveralls(Canvas canvas) {
    final bibPath = Path()
      ..moveTo(0, 65)
      ..quadraticBezierTo(50, 68, 100, 65)
      ..lineTo(100, 104)
      ..lineTo(0, 104)
      ..close();
    canvas.drawPath(bibPath, Paint()..color = _overallsBlue);

    if (!isCompact) {
      final strapPaint = Paint()..color = _overallsBlue;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(25, 61, 7, 12), const Radius.circular(1.5)),
        strapPaint,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(68, 61, 7, 12), const Radius.circular(1.5)),
        strapPaint,
      );

      final bucklePaint = Paint()
        ..color = _buckleBlue
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(25.5, 69, 6, 6), const Radius.circular(1)),
        bucklePaint,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(68.5, 69, 6, 6), const Radius.circular(1)),
        bucklePaint,
      );
    }
  }

  void _paintAmbientEffects(Canvas canvas) {
    final eased = Curves.easeInOut.transform(loopValue);
    const lampCenter = Offset(50, 27.5);

    Color glowColor = _glowAmber;
    double glowOpacity = 0.0;
    double glowRadius = 56.0;

    switch (currentState) {
      case MascotState.normal:
        glowColor = _glowAmber;
        glowOpacity = lerpDouble(0.75, 1.0, eased)!;
        glowRadius = 54.0;
        break;
      case MascotState.saving:
        glowColor = _glowGreen;
        glowOpacity = lerpDouble(0.75, 1.0, eased)!;
        glowRadius = 56.0;
        break;
      case MascotState.overuse:
        glowColor = _glowAmber;
        glowOpacity = 0.95;
        glowRadius = 56.0 * lerpDouble(1.0, 1.18, eased)!;
        break;
      case MascotState.dead:
        glowOpacity = 0.0;
        break;
      case MascotState.reward:
        glowColor = Color.lerp(_glowAmber, _glowGreen, eased)!;
        glowOpacity = 0.95;
        glowRadius = 58.0 * lerpDouble(1.0, 1.16, eased)!;
        break;
    }

    if (transitionProgress < 1.0 && previousState == MascotState.dead) {
      glowOpacity *= transitionProgress;
    } else if (currentState == MascotState.dead && transitionProgress < 1.0) {
      glowColor = previousState == MascotState.saving ? _glowGreen : _glowAmber;
      glowOpacity = 0.85 * (1.0 - transitionProgress);
    }

    if (glowOpacity > 0.01) {
      final gradient = RadialGradient(
        colors: [
          glowColor.withValues(alpha: 0.95 * glowOpacity),
          glowColor.withValues(alpha: 0.42 * glowOpacity),
          glowColor.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.48, 1.0],
      );
      canvas.drawCircle(
        lampCenter,
        glowRadius,
        Paint()
          ..shader = gradient.createShader(
            Rect.fromCircle(center: lampCenter, radius: glowRadius),
          ),
      );
    }

    if (!_isAnyClassic) {
      final overuseAlpha = currentState == MascotState.overuse
          ? transitionProgress * lerpDouble(0.35, 0.80, eased)!
          : (previousState == MascotState.overuse
              ? (1.0 - transitionProgress) * 0.6
              : 0.0);

      if (overuseAlpha > 0.01) {
        final rayPaint = Paint()
          ..color = _glowAmber.withValues(alpha: overuseAlpha)
          ..strokeWidth = 3.6
          ..strokeCap = StrokeCap.round;

        final rayStretch = lerpDouble(0.85, 1.15, eased)!;
        const angles = [-90.0, -128.0, -52.0, -162.0, -18.0];

        for (final deg in angles) {
          final rad = deg * math.pi / 180.0;
          const innerR = 16.0;
          final outerR = 29.0 * rayStretch;
          final start =
              lampCenter + Offset(math.cos(rad), math.sin(rad)) * innerR;
          final end =
              lampCenter + Offset(math.cos(rad), math.sin(rad)) * outerR;
          canvas.drawLine(start, end, rayPaint);
        }
      }
    }

    final rewardAlpha = currentState == MascotState.reward
        ? transitionProgress
        : (previousState == MascotState.reward
            ? 1.0 - transitionProgress
            : 0.0);

    if (rewardAlpha > 0.01) {
      _paintSparkle(canvas, const Offset(15, 16), 7.5 * (0.6 + 0.5 * eased),
          _glowGreen.withValues(alpha: rewardAlpha));
      _paintSparkle(canvas, const Offset(85, 14), 8.0 * (1.1 - 0.5 * eased),
          _glowAmber.withValues(alpha: rewardAlpha));
      _paintSparkle(canvas, const Offset(8, 44), 5.5 * (1.1 - 0.4 * eased),
          _glowGreen.withValues(alpha: rewardAlpha));
      _paintSparkle(canvas, const Offset(92, 42), 5.5 * (0.6 + 0.4 * eased),
          _glowAmber.withValues(alpha: rewardAlpha));
    }
  }

  void _paintClassicRays(Canvas canvas) {
    final eased = Curves.easeInOut.transform(loopValue);
    final overuseAlpha = currentState == MascotState.overuse
        ? transitionProgress * lerpDouble(0.35, 0.80, eased)!
        : (previousState == MascotState.overuse
            ? (1.0 - transitionProgress) * 0.6
            : 0.0);
    if (overuseAlpha <= 0.01) return;

    final rayPaint = Paint()
      ..color = _glowAmber.withValues(alpha: overuseAlpha)
      ..strokeWidth = 2.3
      ..strokeCap = StrokeCap.round;

    const lampCenter = Offset(50, 27.5);
    const rays = <List<double>>[
      [-159.3, 15.6, 26.6],
      [-116.5, 13.6, 24.2],
      [-68.0, 13.3, 23.9],
      [-23.3, 15.1, 26.3],
      [15.2, 17.1, 28.3],
      [52.3, 18.2, 22.9],
      [88.8, 18.5, 28.8],
      [125.6, 18.1, 23.2],
      [162.7, 17.6, 28.6],
    ];
    final rayStretch = lerpDouble(0.85, 1.15, eased)!;
    for (final ray in rays) {
      final rad = ray[0] * math.pi / 180.0;
      final dir = Offset(math.cos(rad), math.sin(rad));
      final start = lampCenter + dir * ray[1];
      final end = lampCenter + dir * (ray[2] * rayStretch);
      canvas.drawLine(start, end, rayPaint);
    }
  }

  void _paintSparkle(Canvas canvas, Offset center, double r, Color color) {
    final path = Path()
      ..moveTo(center.dx, center.dy - r)
      ..quadraticBezierTo(center.dx, center.dy, center.dx + r, center.dy)
      ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy + r)
      ..quadraticBezierTo(center.dx, center.dy, center.dx - r, center.dy)
      ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy - r)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  void _paintBolt(Canvas canvas) {
    final Path boltPath;
    if (_isAnyClassic) {
      boltPath = Path()
        ..moveTo(51.2, 72.8)
        ..lineTo(47.4, 80.6)
        ..lineTo(49.7, 80.6)
        ..lineTo(48.6, 87.0)
        ..lineTo(52.6, 79.9)
        ..lineTo(50.2, 79.9)
        ..close();
    } else {
      boltPath = Path()
        ..moveTo(51.5, 75)
        ..lineTo(44.5, 85)
        ..lineTo(50.0, 85)
        ..lineTo(48.5, 93)
        ..lineTo(55.5, 83)
        ..lineTo(50.0, 83)
        ..close();
    }

    if (currentState == MascotState.overuse) {
      canvas.drawPath(
        boltPath,
        Paint()
          ..color = _glowAmber.withValues(alpha: 0.75)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.2
          ..strokeJoin = StrokeJoin.round,
      );
      canvas.drawPath(boltPath, Paint()..color = _boltWhite);
    } else if (currentState == MascotState.dead) {
      if (_isAnyClassic) {
        canvas.save();
        canvas.translate(-6.5, -3.5);
        canvas.drawPath(
            boltPath, Paint()..color = _boltWhite.withValues(alpha: 0.28));
        canvas.restore();
        canvas.save();
        canvas.translate(6, -2.5);
        canvas.drawPath(
            boltPath, Paint()..color = _boltWhite.withValues(alpha: 0.28));
        canvas.restore();
      }
      final flickerOpacity =
          _computeDeadBoltOpacity() * (_isAnyClassic ? 0.55 : 1.0);
      canvas.drawPath(
        boltPath,
        Paint()..color = _boltWhite.withValues(alpha: flickerOpacity),
      );
    } else if (currentState == MascotState.reward) {
      final rect = _isAnyClassic
          ? const Rect.fromLTWH(47, 72.8, 6, 14.2)
          : const Rect.fromLTWH(44, 75, 12, 18);
      final shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [_glowAmber, _glowGreen],
      ).createShader(rect);
      canvas.drawPath(boltPath, Paint()..shader = shader);
    } else {
      final targetColor =
          currentState == MascotState.saving ? _glowGreen : _boltWhite;
      final prevColor =
          previousState == MascotState.saving ? _glowGreen : _boltWhite;
      final color = Color.lerp(prevColor, targetColor, transitionProgress)!;
      canvas.drawPath(boltPath, Paint()..color = color);
    }
  }

  double _computeDeadBoltOpacity() {
    final totalDuration = 1.6 + deadPauseSeconds;
    final elapsedSeconds = loopValue * totalDuration;
    if (elapsedSeconds >= 1.6) return 0.0;

    final t = elapsedSeconds / 1.6;
    if (t < 0.25) return lerpDouble(1.0, 0.15, t / 0.25)!;
    if (t < 0.50) return lerpDouble(0.15, 0.85, (t - 0.25) / 0.25)!;
    if (t < 0.75) return lerpDouble(0.85, 0.20, (t - 0.50) / 0.25)!;
    return lerpDouble(0.20, 0.0, (t - 0.75) / 0.25)!;
  }

  void _paintBlush(Canvas canvas) {
    if (_isClassicFemale) {
      final alpha = currentState == MascotState.dead ? 0.20 : 0.42;
      final leftRect =
          Rect.fromCenter(center: const Offset(22, 55), width: 18, height: 11);
      final rightRect =
          Rect.fromCenter(center: const Offset(78, 55), width: 18, height: 11);
      final grad = RadialGradient(
        colors: [
          _blushTone.withValues(alpha: alpha),
          _blushTone.withValues(alpha: alpha * 0.57),
          _blushTone.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.55, 1.0],
      );
      canvas.drawOval(leftRect, Paint()..shader = grad.createShader(leftRect));
      canvas.drawOval(
          rightRect, Paint()..shader = grad.createShader(rightRect));
      return;
    }

    if (_isClassic) {
      final alpha = currentState == MascotState.dead ? 0.28 : 0.60;
      final leftRect =
          Rect.fromCenter(center: const Offset(20, 52), width: 19, height: 13);
      final rightRect =
          Rect.fromCenter(center: const Offset(80, 52), width: 19, height: 13);
      final grad = RadialGradient(
        colors: [
          _blushTone.withValues(alpha: alpha),
          _blushTone.withValues(alpha: alpha * 0.57),
          _blushTone.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.55, 1.0],
      );
      canvas.drawOval(leftRect, Paint()..shader = grad.createShader(leftRect));
      canvas.drawOval(
          rightRect, Paint()..shader = grad.createShader(rightRect));
      return;
    }

    final blushAlpha = currentState == MascotState.dead ? 0.30 : 0.68;
    final paint = Paint()..color = _blushTone.withValues(alpha: blushAlpha);
    canvas.drawOval(
        Rect.fromCenter(center: const Offset(24, 54), width: 12, height: 7),
        paint);
    canvas.drawOval(
        Rect.fromCenter(center: const Offset(76, 54), width: 12, height: 7),
        paint);
  }

  void _paintBlendedFace(Canvas canvas) {
    if (transitionProgress < 1.0 && previousState != currentState) {
      _paintFaceForState(canvas, previousState, 1.0 - transitionProgress);
    }
    _paintFaceForState(canvas, currentState, transitionProgress);
  }

  void _paintFaceForState(Canvas canvas, MascotState state, double alpha) {
    if (alpha <= 0.01) return;

    final strokeWidth = _isAnyClassic ? 2.2 : 2.8;
    final eyeY = _isAnyClassic ? 47.44 : 47.0;

    final darkStroke = Paint()
      ..color = _hairColor.withValues(alpha: alpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    final darkFill = Paint()..color = _hairColor.withValues(alpha: alpha);
    final whiteFill = Paint()..color = Colors.white.withValues(alpha: alpha);

    switch (state) {
      case MascotState.normal:
        if (_isAnyClassic) {
          canvas.drawOval(
              Rect.fromCenter(
                  center: Offset(32.9, eyeY), width: 7.32, height: 8.98),
              darkFill);
          canvas.drawOval(
              Rect.fromCenter(
                  center: const Offset(32.05, 45.6), width: 1.7, height: 2.0),
              whiteFill);
          canvas.drawOval(
              Rect.fromCenter(
                  center: Offset(66.9, eyeY), width: 7.32, height: 8.98),
              darkFill);
          canvas.drawOval(
              Rect.fromCenter(
                  center: const Offset(66.05, 45.6), width: 1.7, height: 2.0),
              whiteFill);
          if (_isClassicFemale) _paintLashes(canvas, alpha);
        } else {
          canvas.drawCircle(Offset(34, eyeY), 5.0, darkFill);
          canvas.drawCircle(Offset(32.5, eyeY - 1.5), 1.5, whiteFill);
          canvas.drawCircle(Offset(66, eyeY), 5.0, darkFill);
          canvas.drawCircle(Offset(64.5, eyeY - 1.5), 1.5, whiteFill);
        }

        final smile = _isAnyClassic
            ? (Path()
              ..moveTo(45.6, 61.3)
              ..quadraticBezierTo(50, 65.7, 54.7, 61.3))
            : (Path()
              ..moveTo(42, 60)
              ..quadraticBezierTo(50, 66.5, 58, 60));
        canvas.drawPath(smile, darkStroke);
        break;

      case MascotState.saving:
        final leftEye = Path()
          ..moveTo(29, eyeY + 1.5)
          ..quadraticBezierTo(34, eyeY - 4.0, 39, eyeY + 1.5);
        final rightEye = Path()
          ..moveTo(61, eyeY + 1.5)
          ..quadraticBezierTo(66, eyeY - 4.0, 71, eyeY + 1.5);
        canvas.drawPath(leftEye, darkStroke);
        canvas.drawPath(rightEye, darkStroke);

        final smile = _isAnyClassic
            ? (Path()
              ..moveTo(43.5, 59)
              ..quadraticBezierTo(50, 65, 56.5, 59))
            : (Path()
              ..moveTo(41, 59.5)
              ..quadraticBezierTo(50, 67.5, 59, 59.5));
        canvas.drawPath(smile, darkStroke);
        break;

      case MascotState.overuse:
        if (_isAnyClassic) {
          canvas.drawOval(
              Rect.fromCenter(
                  center: Offset(32.9, eyeY), width: 8.1, height: 9.8),
              darkFill);
          canvas.drawCircle(const Offset(31.95, 45.4), 1.8, whiteFill);
          canvas.drawOval(
              Rect.fromCenter(
                  center: Offset(66.9, eyeY), width: 8.1, height: 9.8),
              darkFill);
          canvas.drawCircle(const Offset(66.05, 45.4), 1.8, whiteFill);
          if (_isClassicFemale) {
            _paintLashes(canvas, alpha);
            canvas.drawPath(
                Path()
                  ..moveTo(28.5, 38)
                  ..quadraticBezierTo(34, 34.5, 39.5, 37),
                darkStroke);
            canvas.drawPath(
                Path()
                  ..moveTo(71.5, 38)
                  ..quadraticBezierTo(66, 34.5, 60.5, 37),
                darkStroke);
          }
          canvas.drawCircle(const Offset(50, 58), 2.8, darkFill);
        } else {
          canvas.drawCircle(Offset(34, eyeY), 6.2, whiteFill);
          canvas.drawCircle(Offset(34, eyeY), 2.5, darkFill);
          canvas.drawCircle(Offset(66, eyeY), 6.2, whiteFill);
          canvas.drawCircle(Offset(66, eyeY), 2.5, darkFill);
          if (_isSpark) {
            // Worried brows on Glowing Spark overuse
            canvas.drawPath(
                Path()
                  ..moveTo(28.5, 38)
                  ..quadraticBezierTo(34, 35.5, 39.5, 37.5),
                darkStroke);
            canvas.drawPath(
                Path()
                  ..moveTo(71.5, 38)
                  ..quadraticBezierTo(66, 35.5, 60.5, 37.5),
                darkStroke);
          }
          canvas.drawOval(
            Rect.fromCenter(
                center: const Offset(50, 61.5), width: 7.5, height: 9.0),
            darkFill,
          );
        }
        break;

      case MascotState.dead:
        final leftSad = Path()
          ..moveTo(29, eyeY)
          ..quadraticBezierTo(34, eyeY + 4.5, 39, eyeY);
        final rightSad = Path()
          ..moveTo(61, eyeY)
          ..quadraticBezierTo(66, eyeY + 4.5, 71, eyeY);
        canvas.drawPath(leftSad, darkStroke);
        canvas.drawPath(rightSad, darkStroke);

        final frown = _isAnyClassic
            ? (Path()
              ..moveTo(44.5, 59.5)
              ..quadraticBezierTo(50, 55, 55.5, 59.5))
            : (Path()
              ..moveTo(42.5, 63.5)
              ..quadraticBezierTo(50, 57.5, 57.5, 63.5));
        canvas.drawPath(frown, darkStroke);
        break;

      case MascotState.reward:
        final leftLaugh = Path()
          ..moveTo(29.5, eyeY - 3.0)
          ..lineTo(38.5, eyeY + 0.5)
          ..lineTo(29.5, eyeY + 3.5);
        final rightLaugh = Path()
          ..moveTo(70.5, eyeY - 3.0)
          ..lineTo(61.5, eyeY + 0.5)
          ..lineTo(70.5, eyeY + 3.5);
        canvas.drawPath(leftLaugh, darkStroke);
        canvas.drawPath(rightLaugh, darkStroke);

        final mouthTop = _isAnyClassic ? 54.0 : 57.5;
        final mouthBottom = _isAnyClassic ? 62.0 : 67.5;
        final laughMouth = Path()
          ..moveTo(42, mouthTop)
          ..quadraticBezierTo(50, mouthTop + 1.5, 58, mouthTop)
          ..cubicTo(58, mouthBottom, 42, mouthBottom, 42, mouthTop)
          ..close();
        canvas.drawPath(laughMouth, darkFill);
        break;
    }
  }

  void _paintLashes(Canvas canvas, double alpha) {
    final lashPaint = Paint()
      ..color = _hairColor.withValues(alpha: alpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
        const Offset(29.9, 44.4), const Offset(26.1, 42.4), lashPaint);
    canvas.drawLine(
        const Offset(29.1, 47.0), const Offset(25.1, 46.4), lashPaint);
    canvas.drawLine(
        const Offset(69.5, 44.4), const Offset(73.3, 42.4), lashPaint);
    canvas.drawLine(
        const Offset(70.3, 47.0), const Offset(74.3, 46.4), lashPaint);
  }

  /// One light profile per state. Everything that glows reads this, and it
  /// uses the same eased loop value as the big halo, so all light pulses together.
  /// Returns (k = lamp bloom strength, rs = bloom radius scale,
  /// color, bodyAlpha = body glow opacity). The body never scales or moves.
  (double, double, Color, double) _lightProfile() {
    final e = Curves.easeInOut.transform(loopValue);
    double k = 0.0;
    double rs = 1.0;
    double body = 0.0;
    Color color = _glowAmber;
    switch (currentState) {
      case MascotState.normal:
        k = lerpDouble(0.55, 1.0, e)!;
        rs = lerpDouble(0.94, 1.06, e)!;
        body = lerpDouble(0.04, 0.16, e)!;
        break;
      case MascotState.saving:
        // Steady: small swing, same slow breath.
        color = _glowGreen;
        k = lerpDouble(0.70, 1.0, e)!;
        rs = lerpDouble(0.97, 1.03, e)!;
        body = lerpDouble(0.06, 0.12, e)!;
        break;
      case MascotState.overuse:
        // Dim and unsteady: low base, wide radius, deterministic shimmer.
        // flicker stays in 0.8..1.0; it is constant when loopValue is frozen.
        final flicker = 1.0 -
            _flickerDepth * (0.5 + 0.5 * math.sin(loopValue * _flickerFreq));
        k = lerpDouble(0.45, 0.85, e)! * flicker;
        rs = _bloomOveruseScale * lerpDouble(0.96, 1.04, e)!;
        body = lerpDouble(0.02, 0.08, e)! * flicker;
        break;
      case MascotState.reward:
        // Bright: full strength, wider bloom, strongest body glow.
        color = Color.lerp(_glowAmber, _glowGreen, e)!;
        k = lerpDouble(0.85, 1.0, e)!;
        rs = _bloomRewardScale * lerpDouble(0.98, 1.05, e)!;
        body = lerpDouble(0.08, 0.20, e)!;
        break;
      case MascotState.dead:
        // Fade out only during the transition into dead, then nothing.
        if (transitionProgress < 1.0) {
          k = 0.85 * (1.0 - transitionProgress);
          color = previousState == MascotState.saving ? _glowGreen : _glowAmber;
        }
        break;
    }
    if (currentState != MascotState.dead &&
        previousState == MascotState.dead &&
        transitionProgress < 1.0) {
      k *= transitionProgress;
      body *= transitionProgress;
    }
    return (k, rs, color, body);
  }

  /// Radial disc with a 3-stop alpha ramp, optionally squashed or stretched
  /// vertically, blended with BlendMode.screen so it only ever brightens.
  void _paintBloomDisc(
    Canvas canvas,
    Offset center,
    double radius,
    Color color,
    List<double> alphas,
    List<double> stops, {
    double scaleY = 1.0,
  }) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(1.0, scaleY);
    canvas.drawCircle(
      Offset.zero,
      radius,
      Paint()
        ..blendMode = BlendMode.screen
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: alphas[0]),
            color.withValues(alpha: alphas[1]),
            color.withValues(alpha: alphas[2]),
          ],
          stops: stops,
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: radius)),
    );
    canvas.restore();
  }

  /// Spill on the strap and cheek, plus the tight glow at the lens.
  /// Called after the housing and BEFORE the lens disc is filled, so the lens
  /// keeps its true colour and the glow only lights the housing and skin.
  void _paintLampBloomOuter(Canvas canvas, Offset center, double lensR) {
    final (k, rs, color, _) = _lightProfile();
    if (k <= 0.01) return;
    // Strap spill (wide, flat band)
    _paintBloomDisc(canvas, center, lensR * _bloomStrapK * rs, color,
        [0.30 * k, 0.12 * k, 0.0], const [0.0, 0.5, 1.0],
        scaleY: _bloomStrapSquash);
    // Cheek spill (tall, sits below the lamp)
    _paintBloomDisc(
        canvas,
        center + Offset(0, lensR * _bloomCheekDropK),
        lensR * _bloomCheekK * rs,
        color,
        [0.30 * k, 0.11 * k, 0.0],
        const [0.0, 0.55, 1.0],
        scaleY: _bloomCheekStretch);
    // Tight glow at the lens
    _paintBloomDisc(canvas, center, lensR * _bloomGlowK * rs, color,
        [0.55 * k, 0.24 * k, 0.0], const [0.0, 0.45, 1.0]);
  }

  /// Brighter core inside the lens. Called after the lens fill and BEFORE the
  /// highlight, so the highlight stays on top and is never washed out.
  void _paintLampBloomCore(
      Canvas canvas, Offset center, double lensR, Color lens) {
    if (currentState == MascotState.dead) return;
    final (k, _, _, _) = _lightProfile();
    if (k <= 0.01) return;
    final coreR = lensR * _bloomCoreK;
    canvas.save();
    canvas.clipPath(
        Path()..addOval(Rect.fromCircle(center: center, radius: lensR)));
    canvas.drawCircle(
      center,
      coreR,
      Paint()
        ..blendMode = BlendMode.screen
        ..shader = RadialGradient(
          colors: [
            Color.lerp(lens, Colors.white, 0.65)!.withValues(alpha: 0.85 * k),
            Color.lerp(lens, Colors.white, 0.25)!.withValues(alpha: 0.40 * k),
            lens.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.6, 1.0],
        ).createShader(Rect.fromCircle(center: center, radius: coreR)),
    );
    canvas.restore();
  }

  /// Soft light from within. [alpha] comes from _lightProfile (opacity only).
  /// No scale, no offset: the body never moves. [exclude] is cut out of the
  /// clip (the hair on human styles). Nothing is drawn in dead.
  void _paintBodyGlow(
    Canvas canvas,
    Path clip,
    Offset center,
    double radius,
    Color color,
    double alpha, {
    Path? exclude,
  }) {
    if (currentState == MascotState.dead || alpha <= 0.002) return;
    canvas.save();
    canvas.clipPath(exclude == null
        ? clip
        : Path.combine(PathOperation.difference, clip, exclude));
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..blendMode = BlendMode.screen
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: alpha),
            color.withValues(alpha: alpha * 0.45),
            color.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.6, 1.0],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
    canvas.restore();
  }

  void _paintHeadlamp(Canvas canvas) {
    const center = Offset(50, 27.5);
    final outerR = _isAnyClassic ? 12.1 : 11.0;
    final innerR = _isAnyClassic ? 10.6 : 9.5;
    final lensR = _isAnyClassic ? 7.9 : 7.2;

    if (_isAnyClassic) {
      final shadowRect = Rect.fromCenter(
          center: const Offset(50, 41.8), width: 28, height: 19.6);
      final shadowGrad = RadialGradient(
        colors: [
          const Color(0xFF2A2320).withValues(alpha: 0.34),
          const Color(0xFF2A2320).withValues(alpha: 0.16),
          const Color(0xFF2A2320).withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.55, 1.0],
      );
      canvas.drawOval(
        shadowRect,
        Paint()..shader = shadowGrad.createShader(shadowRect),
      );

      canvas.drawCircle(
          center, outerR, Paint()..color = const Color(0xFF1A1D22));
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: 11.75),
        0.26,
        2.62,
        false,
        Paint()
          ..color = const Color(0xFFA6AEB8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.7,
      );
      canvas.drawCircle(
          center, innerR, Paint()..color = const Color(0xFF4A5058));
    } else {
      canvas.drawOval(
        Rect.fromCenter(
          center: const Offset(50, 29.2),
          width: outerR * 2.1,
          height: outerR * 1.9,
        ),
        Paint()..color = _hairColor.withValues(alpha: 0.25),
      );
      canvas.drawCircle(center, outerR, Paint()..color = _lampRim);
      canvas.drawCircle(center, innerR, Paint()..color = _lampHousing);
    }

    Color lensColor;
    if (currentState == MascotState.dead) {
      lensColor = _lensDead;
    } else if (currentState == MascotState.saving) {
      lensColor = _glowGreen;
    } else if (currentState == MascotState.reward) {
      lensColor = Color.lerp(
        _glowAmber,
        _glowGreen,
        Curves.easeInOut.transform(loopValue),
      )!;
    } else {
      lensColor = _glowAmber;
    }

    _paintLampBloomOuter(canvas, center, lensR); // BLOOM (before lens fill)
    canvas.drawCircle(center, lensR, Paint()..color = lensColor);
    _paintLampBloomCore(
        canvas, center, lensR, lensColor); // BLOOM (before highlight)

    if (currentState == MascotState.dead) {
      final crackPaint = Paint()
        ..color = _lampHousing.withValues(alpha: 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round;

      final crack = Path()
        ..moveTo(47.5, 21.5)
        ..lineTo(50.5, 26.0)
        ..lineTo(48.0, 29.5)
        ..lineTo(51.5, 33.5)
        ..moveTo(50.5, 26.0)
        ..lineTo(54.5, 27.5);
      canvas.drawPath(crack, crackPaint);
    } else if (_isAnyClassic) {
      canvas.drawOval(
        Rect.fromCenter(
            center: const Offset(48.2, 24.3), width: 5.2, height: 4.7),
        Paint()..color = const Color(0xFFFFF7DC).withValues(alpha: 0.95),
      );
    } else {
      final highlight = Path()
        ..addArc(
          Rect.fromCircle(center: center, radius: lensR * 0.7),
          -2.4,
          1.15,
        );
      canvas.drawPath(
        highlight,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _UnifiedEcoWattPainter oldDelegate) {
    return oldDelegate.style != style ||
        oldDelegate.currentState != currentState ||
        oldDelegate.previousState != previousState ||
        oldDelegate.transitionProgress != transitionProgress ||
        oldDelegate.loopValue != loopValue ||
        oldDelegate.isCompact != isCompact;
  }
}
