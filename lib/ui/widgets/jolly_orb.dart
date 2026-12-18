import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

enum JollyState {
  idle,
  hi,
  listening,
  thinking,
  speaking,
  error,
}

class JollyOrb extends StatefulWidget {
  final JollyState state;
  final double audioLevel;
  final double size;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const JollyOrb({
    super.key,
    required this.state,
    this.audioLevel = 0.0,
    this.size = 64.0,
    this.onTap,
    this.onLongPress,
  });

  @override
  State<JollyOrb> createState() => _JollyOrbState();
}

class _JollyOrbState extends State<JollyOrb>
    with SingleTickerProviderStateMixin {
  ui.FragmentProgram? _program;
  late final Ticker _ticker;

  double _time = 0.0;
  Duration _lastElapsed = Duration.zero;
  double _smoothAudio = 0.0;

  Offset _pokePos = Offset.zero;
  double _pokeForce = 0.0;
  double _pokeVel = 0.0;

  double _hiTimer = 0.0;
  double _errorTimer = 0.0;

  final math.Random _rng = math.Random();
  double _nextBlinkIn = 3.2;
  double _blinkProgress = 0.0;
  bool _isBlinking = false;

  @override
  void initState() {
    super.initState();
    _loadShader();
    _ticker = createTicker(_onTick)..start();
  }

  Future<void> _loadShader() async {
    try {
      final program =
          await ui.FragmentProgram.fromAsset('shaders/jolly_orb.frag');
      if (mounted) {
        setState(() => _program = program);
      }
    } catch (_) {
      // Fallback painter renders automatically if shader fails to load.
    }
  }

  @override
  void didUpdateWidget(covariant JollyOrb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.state != oldWidget.state) {
      if (widget.state == JollyState.hi) {
        _hiTimer = 0.0;
        _pokeVel = -3.8;
      } else if (widget.state == JollyState.error) {
        _errorTimer = 0.0;
      }
    }
  }

  void _onTick(Duration elapsed) {
    final dt =
        ((elapsed - _lastElapsed).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _lastElapsed = elapsed;
    _time += dt;

    final targetAudio = widget.audioLevel.clamp(0.0, 1.0);
    _smoothAudio += (targetAudio - _smoothAudio) * (1.0 - math.exp(-14.0 * dt));

    const stiffness = 170.0;
    const damping = 9.5;
    final springAccel = -stiffness * _pokeForce - damping * _pokeVel;
    _pokeVel += springAccel * dt;
    _pokeForce += _pokeVel * dt;

    if (widget.state == JollyState.hi) {
      _hiTimer += dt;
    } else if (widget.state == JollyState.error) {
      _errorTimer += dt;
    }

    _nextBlinkIn -= dt;
    if (_nextBlinkIn <= 0.0 && !_isBlinking) {
      _isBlinking = true;
      _blinkProgress = 0.0;
      final baseDelay = widget.state == JollyState.speaking ? 1.8 : 3.0;
      _nextBlinkIn = baseDelay + _rng.nextDouble() * 2.2;
    }
    if (_isBlinking) {
      _blinkProgress += dt * 7.5;
      if (_blinkProgress >= 2.0) {
        _isBlinking = false;
        _blinkProgress = 0.0;
      }
    }

    setState(() {});
  }

  void _handleTapDown(TapDownDetails details) {
    HapticFeedback.lightImpact();
    final center = widget.size / 2.0;
    final dx = ((details.localPosition.dx - center) / center).clamp(-1.0, 1.0);
    final dy = ((details.localPosition.dy - center) / center).clamp(-1.0, 1.0);
    _pokePos = Offset(dx, dy);
    _pokeForce = 1.0;
    _pokeVel = 4.2;
    widget.onTap?.call();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    double bobY = math.sin(_time * 2.0) * (widget.size * 0.035);
    double shakeX = 0.0;
    double squash = math.sin(_time * 2.0 - 0.6) * 0.08;
    double errorTint = 0.0;

    switch (widget.state) {
      case JollyState.idle:
        break;
      case JollyState.hi:
        final hop = math.sin(_hiTimer * 7.5).abs();
        final decay = math.exp(-_hiTimer * 0.85);
        bobY = -hop * widget.size * 0.14 * decay;
        squash = math.cos(_hiTimer * 15.0) * 0.45 * decay;
        break;
      case JollyState.listening:
        squash = -0.08 + _smoothAudio * 0.25 * math.sin(_time * 9.0);
        break;
      case JollyState.thinking:
        bobY = math.sin(_time * 1.4) * (widget.size * 0.025);
        squash = math.sin(_time * 2.8) * 0.06;
        break;
      case JollyState.speaking:
        final pulse = math.sin(_time * 13.0) * (0.15 + _smoothAudio * 0.55);
        squash = pulse;
        bobY = -pulse.abs() * (widget.size * 0.05);
        break;
      case JollyState.error:
        final decay = math.exp(-_errorTimer * 3.8);
        shakeX = math.sin(_errorTimer * 42.0) * widget.size * 0.1 * decay;
        errorTint = decay.clamp(0.0, 1.0);
        squash = 0.16 * math.sin(_errorTimer * 24.0) * decay;
        break;
    }

    final blinkAmt = _isBlinking
        ? (_blinkProgress <= 1.0 ? _blinkProgress : 2.0 - _blinkProgress)
            .clamp(0.0, 1.0)
        : 0.0;

    return GestureDetector(
      onTapDown: _handleTapDown,
      onLongPress: widget.onLongPress,
      behavior: HitTestBehavior.opaque,
      child: Transform.translate(
        offset: Offset(shakeX, bobY),
        child: SizedBox(
          width: widget.size,
          height: widget.size,
          child: CustomPaint(
            painter: _JollyOrbPainter(
              program: _program,
              time: _time,
              audioLevel: _smoothAudio,
              state: widget.state,
              pokePos: _pokePos,
              pokeForce: _pokeForce,
              squash: squash,
              errorTint: errorTint,
              blinkAmount: blinkAmt,
            ),
          ),
        ),
      ),
    );
  }
}

class _JollyOrbPainter extends CustomPainter {
  final ui.FragmentProgram? program;
  final double time;
  final double audioLevel;
  final JollyState state;
  final Offset pokePos;
  final double pokeForce;
  final double squash;
  final double errorTint;
  final double blinkAmount;

  _JollyOrbPainter({
    required this.program,
    required this.time,
    required this.audioLevel,
    required this.state,
    required this.pokePos,
    required this.pokeForce,
    required this.squash,
    required this.errorTint,
    required this.blinkAmount,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    if (program != null) {
      final shader = program!.fragmentShader();
      shader.setFloat(0, size.width);
      shader.setFloat(1, size.height);
      shader.setFloat(2, time);
      shader.setFloat(3, audioLevel);
      shader.setFloat(4, state.index.toDouble());
      shader.setFloat(5, pokePos.dx);
      shader.setFloat(6, pokePos.dy);
      shader.setFloat(7, pokeForce);
      shader.setFloat(8, squash);
      shader.setFloat(9, errorTint);

      canvas.drawRect(rect, Paint()..shader = shader);
    } else {
      final r = size.shortestSide * 0.42;
      final center = rect.center;
      final fallbackPaint = Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.35, -0.4),
          radius: 0.9,
          colors: [Color(0xFFFFFFFF), Color(0xFFE2E8F0), Color(0xFFCBD5E1)],
        ).createShader(Rect.fromCircle(center: center, radius: r));
      canvas.drawCircle(center, r, fallbackPaint);
    }

    _paintFace(canvas, size);
  }

  void _paintFace(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final center = Offset(size.width / 2, size.height / 2);

    double gazeX = -pokePos.dx * pokeForce * s * 0.045;
    double gazeY = -pokePos.dy * pokeForce * s * 0.045;

    if (state == JollyState.thinking) {
      gazeX += math.sin(time * 1.6) * s * 0.055;
      gazeY += -s * 0.045 + math.cos(time * 1.1) * s * 0.02;
    } else if (state == JollyState.listening) {
      gazeY -= s * 0.015;
    }

    final faceCenter = center + Offset(gazeX, gazeY - s * 0.01);
    final eyeSpacing = s * 0.135;
    final eyeWidth = s * 0.068;
    final baseEyeHeight = s * 0.105;

    final darkPaint = Paint()
      ..color = const Color(0xFF0B0D0C)
      ..style = PaintingStyle.fill;

    final strokePaint = Paint()
      ..color = const Color(0xFF0B0D0C)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (s * 0.024).clamp(1.6, 5.5)
      ..strokeCap = StrokeCap.round;

    final leftEye = faceCenter + Offset(-eyeSpacing, 0);
    final rightEye = faceCenter + Offset(eyeSpacing, 0);

    if (state == JollyState.hi) {
      for (final eye in [leftEye, rightEye]) {
        final arcRect = Rect.fromCenter(
          center: eye + Offset(0, s * 0.02),
          width: eyeWidth * 1.25,
          height: baseEyeHeight * 0.72,
        );
        canvas.drawArc(
            arcRect, math.pi * 1.12, math.pi * 0.76, false, strokePaint);
      }
      final mouthRect = Rect.fromCenter(
        center: faceCenter + Offset(0, s * 0.075),
        width: s * 0.095,
        height: s * 0.055,
      );
      canvas.drawArc(
          mouthRect, math.pi * 0.18, math.pi * 0.64, false, strokePaint);
      return;
    }

    if (state == JollyState.error && errorTint > 0.2) {
      final sq = s * 0.032;
      final leftPath = Path()
        ..moveTo(leftEye.dx - sq, leftEye.dy - sq * 0.75)
        ..lineTo(leftEye.dx + sq * 0.85, leftEye.dy)
        ..lineTo(leftEye.dx - sq, leftEye.dy + sq * 0.75);
      final rightPath = Path()
        ..moveTo(rightEye.dx + sq, rightEye.dy - sq * 0.75)
        ..lineTo(rightEye.dx - sq * 0.85, rightEye.dy)
        ..lineTo(rightEye.dx + sq, rightEye.dy + sq * 0.75);
      canvas.drawPath(leftPath, strokePaint);
      canvas.drawPath(rightPath, strokePaint);
      return;
    }

    double heightScale = 1.0 - blinkAmount * 0.88;
    if (state == JollyState.listening) {
      heightScale *= 1.14;
    } else if (state == JollyState.speaking) {
      heightScale *= (0.95 + audioLevel * 0.14);
    }

    final h =
        (baseEyeHeight * heightScale).clamp(s * 0.016, baseEyeHeight * 1.25);
    final catchlightPaint = Paint()..color = Colors.white;

    for (final eye in [leftEye, rightEye]) {
      final pill = RRect.fromRectAndRadius(
        Rect.fromCenter(center: eye, width: eyeWidth, height: h),
        Radius.circular(eyeWidth / 2),
      );
      canvas.drawRRect(pill, darkPaint);

      if (heightScale > 0.35) {
        canvas.drawCircle(
          eye + Offset(-eyeWidth * 0.18, -h * 0.22),
          eyeWidth * 0.19,
          catchlightPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _JollyOrbPainter oldDelegate) => true;
}
