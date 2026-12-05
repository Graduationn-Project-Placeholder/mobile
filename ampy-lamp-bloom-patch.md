# Ampy lamp bloom + body glow: patch for spec section 3

Everything lives in `_UnifiedEcoWattPainter`. Five edits. Touch nothing else.

## Edit 1: add constants (after `_tieShade`)

```dart
  // ---- Lamp bloom (all human styles; spark has no lamp) ----
  // Every size is a multiple of the lens radius (lensR: 7.9 classic, 7.2 modern).
  static const double _bloomGlowK = 2.4;      // tight glow radius = lensR * 2.4
  static const double _bloomCoreK = 0.93;     // lens core radius  = lensR * 0.93
  static const double _bloomStrapK = 4.6;     // strap spill radius = lensR * 4.6 (squashed to 0.34 tall)
  static const double _bloomStrapSquash = 0.34;
  static const double _bloomCheekK = 3.4;     // cheek spill radius = lensR * 3.4 (stretched to 1.25 tall)
  static const double _bloomCheekStretch = 1.25;
  static const double _bloomCheekDropK = 1.9; // cheek spill centre sits lensR * 1.9 below lens centre
  static const double _bloomOveruseScale = 1.25;
  static const double _bloomRewardScale = 1.15;
  static const double _flickerDepth = 0.2;    // overuse shimmer: multiplier 0.8..1.0
  static const double _flickerFreq = 37.0;    // radians per unit of loopValue
```

## Edit 2: add helpers (directly above `_paintHeadlamp`)

```dart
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
        k = lerpDouble(0.82, 1.0, e)!;
        body = lerpDouble(0.05, 0.12, e)!;
        break;
      case MascotState.saving:
        // Steady: small swing, same slow breath.
        color = _glowGreen;
        k = lerpDouble(0.90, 1.0, e)!;
        body = lerpDouble(0.07, 0.10, e)!;
        break;
      case MascotState.overuse:
        // Dim and unsteady: low base, wide radius, deterministic shimmer.
        // flicker stays in 0.8..1.0; it is constant when loopValue is frozen.
        final flicker =
            1.0 - _flickerDepth * (0.5 + 0.5 * math.sin(loopValue * _flickerFreq));
        k = lerpDouble(0.55, 0.80, e)! * flicker;
        rs = _bloomOveruseScale;
        body = lerpDouble(0.03, 0.07, e)! * flicker;
        break;
      case MascotState.reward:
        // Bright: full strength, wider bloom, strongest body glow.
        color = Color.lerp(_glowAmber, _glowGreen, e)!;
        k = 1.0;
        rs = _bloomRewardScale;
        body = lerpDouble(0.10, 0.18, e)!;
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
  void _paintLampBloomCore(Canvas canvas, Offset center, double lensR, Color lens) {
    if (currentState == MascotState.dead) return;
    final (k, _, _, _) = _lightProfile();
    if (k <= 0.01) return;
    final coreR = lensR * _bloomCoreK;
    canvas.save();
    canvas.clipPath(Path()
      ..addOval(Rect.fromCircle(center: center, radius: lensR)));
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
```

## Edit 3: replace `_paintHeadlamp`

Identical to v5.0 except the three lines marked `// BLOOM`.

```dart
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
    _paintLampBloomCore(canvas, center, lensR, lensColor); // BLOOM (before highlight)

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
```

## Edit 4: two one-line call sites

**4a. Human styles.** In `paint()`, between step 6 (face) and step 7:

```dart
    // 6. Facial Expression (Hidden below 48dp)
    if (!isCompact) {
      _paintBlush(canvas);
      _paintBlendedFace(canvas);
    }

    // 6b. Body glow: opacity breathes, nothing moves. Hair is excluded.
    final (_, _, bodyGlowColor, bodyGlowAlpha) = _lightProfile();
    _paintBodyGlow(canvas, headPath, const Offset(50, 45), 70.0,
        bodyGlowColor, bodyGlowAlpha, exclude: _buildTopHairPath());

    // 7. 3D Headlamp Assembly
    _paintHeadlamp(canvas);
```

(`headPath` is already declared in step 4 of `paint()`. In dead, `_paintBodyGlow` returns early, and during the fade into dead it is skipped because `currentState == dead`.)

**4b. Glowing Spark.** In `_paintGlowingSparkMascot`, right after the `canvas.drawPath(boltPath, Paint()..color = rimColor...)` rim stroke and before `// 3. Glossy Specular Highlight`:

```dart
    // 2b. Body glow, opacity only (spark has no lamp, so no lamp bloom)
    _paintBodyGlow(canvas, boltPath, const Offset(50, 48), 52.0,
        Color.lerp(glowColor, Colors.white, 0.35)!, _lightProfile().$4);
```

`glowColor` is already the per-state colour in that method. `_paintBodyGlow` returns early when dead.

## Edit 5: slower breathing (`_configureLoopForState`, widget state class)

Only the four durations change. Each is the time for one direction; the loop uses `repeat(reverse: true)`, so in-and-out is twice that. Easing is applied in the painter with `Curves.easeInOut`, so there is no spring anywhere in the breathing. (The 300 ms squish on a state change is a Tween with cubic curves, also not a spring; leave it.)

```dart
      case MascotState.normal:
        _loopController.duration = const Duration(milliseconds: 3000); // was 2400
        ...
      case MascotState.saving:
        _loopController.duration = const Duration(milliseconds: 3000); // was 3000
        ...
      case MascotState.overuse:
        _loopController.duration = const Duration(milliseconds: 2000); // was 350
        ...
      case MascotState.reward:
        _loopController.duration = const Duration(milliseconds: 3000); // was 1200
        ...
```

Dead is untouched.

## Reduced motion

Already wired, nothing to add. `build()` stops the loop when `MediaQuery.disableAnimationsOf` is true, and passes `loopValue: 0.5` to the painter. At 0.5 the eased value is 0.5, so every piece of light holds at the midpoint of its range. The overuse shimmer is a pure function of `loopValue`, so it freezes too (flicker = 1 - 0.2 x (0.5 + 0.5 x sin(18.5)) = 0.93). Body scale and offset are never driven by the loop.

## Numbers at a glance

Lamp pieces (k = state strength below, rs = radius scale):

| Piece | Size | Alpha (centre, mid, edge) | Blend |
|---|---|---|---|
| Tight glow | lensR x 2.4 x rs | 0.55k, 0.24k at 45%, 0 | screen |
| Strap spill | lensR x 4.6 x rs, 0.34 tall | 0.30k, 0.12k at 50%, 0 | screen |
| Cheek spill | lensR x 3.4 x rs, 1.25 tall, centre lensR x 1.9 below lens | 0.30k, 0.11k at 55%, 0 | screen |
| Lens core | lensR x 0.93, clipped to lens | 0.85k (65% white), 0.40k at 60%, 0 | screen |
| Body glow | r 70 at (50,45) human, r 52 at (50,48) spark | a, 0.45a at 60%, 0 | screen |

lensR = 7.9 classic, 7.2 modern. Spark has no lamp, so it gets body glow only.

Per state (e = eased loop, 0 to 1):

| State | Colour | k | rs | Body alpha a | Loop (one way) |
|---|---|---|---|---|---|
| Normal | amber | 0.82 to 1.0 | 1.0 | 0.05 to 0.12 | 3.0 s |
| Saving | green | 0.90 to 1.0 | 1.0 | 0.07 to 0.10 | 3.0 s |
| Overuse | amber | (0.55 to 0.80) x flicker | 1.25 | (0.03 to 0.07) x flicker | 2.0 s |
| Reward | amber to green | 1.0 | 1.15 | 0.10 to 0.18 | 3.0 s |
| Dead | none | 0 | | 0 | unchanged |

flicker = 1 - 0.2 x (0.5 + 0.5 x sin(37 x loopValue)), so it stays between 0.8 and 1.0.

Why it does not wash out the highlight or fight the halo: the tight glow and spill are drawn before the lens fill, the core is clipped to the lens and drawn before the highlight, and the highlight is drawn last, unchanged. All pieces use screen blend, which only brightens and never exceeds white. The big halo sits behind the head and is untouched; the bloom adds at most 0.55 alpha within 19 units of the lens, where the halo is already covered by the head.
