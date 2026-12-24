import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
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

enum _JollyIdleMood {
  normal,
  lookingLeft,
  lookingRight,
  lookingAtUser,
  happyWiggle,
  sleeping,
}

class _JollyAnimData extends ChangeNotifier {
  ui.FragmentShader? shader;
  double time = 0.0;
  double audioLevel = 0.0;
  double squash = 0.0;
  double blink = 0.0;
  double shake = 0.0;
  double eyeX = 0.0;
  double eyeY = 0.0;
  double sleep = 0.0;
  double tilt = 0.0;
  double squint = 0.0;
  double ripple = 0.0;
  double shimmer = 0.0;
  double errorTint = 0.0;

  void notify() => notifyListeners();
}

/// Pure-native GLSL 3D Jolly orb with smooth morph transitions between all states,
/// zero-rebuild repainting, 100% transparent background, and cute idle moods.
class JollyOrb extends StatefulWidget {
  const JollyOrb({
    super.key,
    this.state = JollyState.idle,
    this.audioLevel = 0.0,
    this.audioLevelListenable,
    this.size = 64,
    this.onTap,
  });

  final JollyState state;
  final double audioLevel;
  final ValueListenable<double>? audioLevelListenable;
  final double size;
  final VoidCallback? onTap;

  @override
  State<JollyOrb> createState() => _JollyOrbState();
}

class _JollyOrbState extends State<JollyOrb> with SingleTickerProviderStateMixin {
  static ui.FragmentProgram? _cachedProgram;

  late final Ticker _ticker;
  final _JollyAnimData _anim = _JollyAnimData();
  final math.Random _rng = math.Random();

  double _squashVel = 0.0;
  double _tiltVel = 0.0;
  double _targetEyeX = 0.0;
  double _targetEyeY = 0.0;
  double _targetSleep = 0.0;
  double _targetTilt = 0.0;
  double _smoothedAudio = 0.0;
  _JollyIdleMood _mood = _JollyIdleMood.normal;

  Duration _lastTick = Duration.zero;
  Timer? _blinkTimer;
  Timer? _moodTimer;

  @override
  void initState() {
    super.initState();
    _anim.audioLevel = widget.audioLevel;
    widget.audioLevelListenable?.addListener(_onAudioLevelChanged);
    _loadShader();
    _ticker = createTicker(_onTick)..start();
    _scheduleBlink();
    _scheduleRandomMood();
  }

  void _onAudioLevelChanged() {
    _smoothedAudio =
        (widget.audioLevelListenable?.value ?? widget.audioLevel).clamp(0.0, 1.0);
  }

  Future<void> _loadShader() async {
    try {
      _cachedProgram ??=
          await ui.FragmentProgram.fromAsset('shaders/jolly_orb.frag');
      if (mounted) {
        _anim.shader = _cachedProgram!.fragmentShader();
        _anim.notify();
      }
    } catch (_) {}
  }

  void _scheduleBlink() {
    _blinkTimer?.cancel();
    final delayMs = 2200 + _rng.nextInt(2800);
    _blinkTimer = Timer(Duration(milliseconds: delayMs), () async {
      if (!mounted) return;
      if (widget.state != JollyState.hi &&
          widget.state != JollyState.error &&
          _mood != _JollyIdleMood.sleeping) {
        _anim.blink = 1.0;
        await Future<void>.delayed(const Duration(milliseconds: 105));
        if (mounted) _anim.blink = 0.0;
      }
      _scheduleBlink();
    });
  }

  void _scheduleRandomMood() {
    _moodTimer?.cancel();
    final delaySec = 3 + _rng.nextInt(4);
    _moodTimer = Timer(Duration(seconds: delaySec), () {
      if (!mounted) return;
      if (widget.state == JollyState.idle) {
        final roll = _rng.nextInt(100);
        final _JollyIdleMood next;
        if (roll < 8) {
          next = _JollyIdleMood.sleeping;
        } else if (roll < 28) {
          next = _JollyIdleMood.lookingLeft;
        } else if (roll < 44) {
          next = _JollyIdleMood.lookingRight;
        } else if (roll < 64) {
          next = _JollyIdleMood.lookingAtUser;
        } else if (roll < 86) {
          next = _JollyIdleMood.happyWiggle;
        } else {
          next = _JollyIdleMood.normal;
        }
        _mood = next;
        switch (next) {
          case _JollyIdleMood.normal:
            _targetEyeX = 0.0;
            _targetEyeY = 0.0;
            _targetSleep = 0.0;
            _targetTilt = 0.0;
          case _JollyIdleMood.lookingLeft:
            _targetEyeX = -0.055;
            _targetEyeY = -0.008;
            _targetSleep = 0.0;
            _targetTilt = -0.14;
          case _JollyIdleMood.lookingRight:
            _targetEyeX = 0.055;
            _targetEyeY = 0.006;
            _targetSleep = 0.0;
            _targetTilt = 0.14;
          case _JollyIdleMood.lookingAtUser:
            _targetEyeX = 0.0;
            _targetEyeY = 0.025;
            _targetSleep = 0.0;
            _targetTilt = 0.0;
          case _JollyIdleMood.happyWiggle:
            _targetEyeX = 0.0;
            _targetEyeY = 0.015;
            _targetSleep = 0.0;
            _targetTilt = 0.0;
            _squashVel += 2.6;
            _tiltVel += 3.0;
          case _JollyIdleMood.sleeping:
            _targetEyeX = 0.0;
            _targetEyeY = -0.02;
            _targetSleep = 1.0;
            _targetTilt = 0.08;
        }
      } else {
        _mood = _JollyIdleMood.normal;
        _targetEyeX = 0.0;
        _targetEyeY = 0.0;
        _targetSleep = 0.0;
        _targetTilt = 0.0;
      }
      _scheduleRandomMood();
    });
  }

  void _onTick(Duration elapsed) {
    final dt = _lastTick == Duration.zero
        ? 0.016
        : ((elapsed - _lastTick).inMicroseconds / 1000000.0).clamp(0.001, 0.05);
    _lastTick = elapsed;
    _anim.time += dt;

    // Smoothly morph audioLevel & all state weights (never snap!)
    final morph = 1.0 - math.exp(-7.0 * dt);
    _anim.audioLevel += (_smoothedAudio - _anim.audioLevel) * (1.0 - math.exp(-12.0 * dt));

    final targetSquint =
        (widget.state == JollyState.hi || widget.state == JollyState.error) ? 1.0 : 0.0;
    final targetRipple =
        (widget.state == JollyState.listening || widget.state == JollyState.speaking) ? 1.0 : 0.0;
    final targetShimmer = (widget.state == JollyState.thinking) ? 1.0 : 0.0;
    final targetError = (widget.state == JollyState.error) ? 1.0 : 0.0;

    _anim.squint += (targetSquint - _anim.squint) * morph;
    _anim.ripple += (targetRipple - _anim.ripple) * morph;
    _anim.shimmer += (targetShimmer - _anim.shimmer) * morph;
    _anim.errorTint += (targetError - _anim.errorTint) * morph;

    final breathSpeed = _mood == _JollyIdleMood.sleeping ? 1.2 : 2.3;
    final breathAmp = _mood == _JollyIdleMood.sleeping ? 0.09 : 0.045;
    double targetSquash = math.sin(_anim.time * breathSpeed) * breathAmp;

    if (widget.state == JollyState.hi) {
      targetSquash = math.sin(_anim.time * 10.5) * 0.28;
    } else if (widget.state == JollyState.speaking) {
      targetSquash = (_anim.audioLevel * 0.30) * math.sin(_anim.time * 14.0);
    } else if (widget.state == JollyState.listening) {
      // Cute attentive perk-up + gentle listening bounce synced to voice level
      targetSquash = -0.14 - _anim.audioLevel * 0.18 + math.sin(_anim.time * 6.5) * 0.06;
    }

    const stiffness = 155.0;
    const damping = 9.5;
    final force = (targetSquash - _anim.squash) * stiffness;
    _squashVel = (_squashVel + force * dt) * math.exp(-damping * dt);
    _anim.squash += _squashVel * dt;

    final tiltGoal = _mood == _JollyIdleMood.happyWiggle
        ? math.sin(_anim.time * 7.5) * 0.25
        : _targetTilt;
    final tiltForce = (tiltGoal - _anim.tilt) * 120.0;
    _tiltVel = (_tiltVel + tiltForce * dt) * math.exp(-8.5 * dt);
    _anim.tilt += _tiltVel * dt;

    final eyeLerp = 1.0 - math.exp(-6.0 * dt);
    if (widget.state == JollyState.listening) {
      // Perked-up attentive look toward the user
      _anim.eyeX += (0.0 - _anim.eyeX) * eyeLerp;
      _anim.eyeY += (0.032 - _anim.eyeY) * eyeLerp;
      _anim.sleep += (0.0 - _anim.sleep) * eyeLerp;
    } else if (widget.state == JollyState.thinking) {
      _anim.eyeX += (math.sin(_anim.time * 2.2) * 0.05 - _anim.eyeX) * eyeLerp;
      _anim.eyeY += (math.cos(_anim.time * 1.5) * 0.025 - _anim.eyeY) * eyeLerp;
      _anim.sleep += (0.0 - _anim.sleep) * eyeLerp;
    } else if (widget.state != JollyState.idle) {
      _anim.eyeX += (0.0 - _anim.eyeX) * eyeLerp;
      _anim.eyeY += (0.0 - _anim.eyeY) * eyeLerp;
      _anim.sleep += (0.0 - _anim.sleep) * eyeLerp;
    } else {
      _anim.eyeX += (_targetEyeX - _anim.eyeX) * eyeLerp;
      _anim.eyeY += (_targetEyeY - _anim.eyeY) * eyeLerp;
      _anim.sleep += (_targetSleep - _anim.sleep) * eyeLerp;
    }

    if (widget.state == JollyState.error) {
      _anim.shake = math.sin(_anim.time * 32.0) * 0.7;
    } else {
      _anim.shake *= math.exp(-14.0 * dt);
    }

    _anim.notify();
  }

  void _handleTap() {
    HapticFeedback.lightImpact();
    _mood = _JollyIdleMood.normal;
    _targetSleep = 0.0;
    _targetEyeX = 0.0;
    _targetEyeY = 0.0;
    _targetTilt = 0.0;
    _squashVel += 4.8;
    _tiltVel += (_rng.nextBool() ? 1 : -1) * 3.2;
    widget.onTap?.call();
  }

  @override
  void didUpdateWidget(covariant JollyOrb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.audioLevelListenable != widget.audioLevelListenable) {
      oldWidget.audioLevelListenable?.removeListener(_onAudioLevelChanged);
      widget.audioLevelListenable?.addListener(_onAudioLevelChanged);
    }
    if (oldWidget.audioLevel != widget.audioLevel &&
        widget.audioLevelListenable == null) {
      _smoothedAudio = widget.audioLevel.clamp(0.0, 1.0);
    }
    if (oldWidget.state != widget.state && widget.state == JollyState.hi) {
      _squashVel += 4.0;
    }
  }

  @override
  void dispose() {
    widget.audioLevelListenable?.removeListener(_onAudioLevelChanged);
    _blinkTimer?.cancel();
    _moodTimer?.cancel();
    _ticker.dispose();
    _anim.shader?.dispose();
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _handleTap,
      behavior: HitTestBehavior.opaque,
      child: RepaintBoundary(
        child: SizedBox(
          width: widget.size,
          height: widget.size,
          child: CustomPaint(
            painter: _JollyOrbPainter(_anim),
          ),
        ),
      ),
    );
  }
}

class _JollyOrbPainter extends CustomPainter {
  _JollyOrbPainter(this.anim) : super(repaint: anim);

  final _JollyAnimData anim;

  @override
  void paint(Canvas canvas, Size size) {
    // Expanding lime sonar rings when listening so it's unmistakable on any screen
    if (anim.ripple > 0.08) {
      final center = Offset(size.width / 2, size.height / 2);
      final baseR = size.width * 0.36;
      for (int i = 0; i < 2; i++) {
        final phase = (anim.time * 0.9 + i * 0.5) % 1.0;
        final radius = baseR + phase * size.width * (0.18 + anim.audioLevel * 0.08);
        final alpha = (1.0 - phase) * 0.55 * anim.ripple;
        canvas.drawCircle(
          center,
          radius,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.2
            ..color = Color.fromRGBO(163, 230, 53, alpha),
        );
      }
    }

    final shader = anim.shader;
    if (shader != null) {
      shader
        ..setFloat(0, size.width)
        ..setFloat(1, size.height)
        ..setFloat(2, anim.time)
        ..setFloat(3, anim.audioLevel)
        ..setFloat(4, anim.squash)
        ..setFloat(5, anim.blink)
        ..setFloat(6, anim.shake)
        ..setFloat(7, anim.eyeX)
        ..setFloat(8, anim.eyeY)
        ..setFloat(9, anim.sleep)
        ..setFloat(10, anim.tilt)
        ..setFloat(11, anim.squint)
        ..setFloat(12, anim.ripple)
        ..setFloat(13, anim.shimmer)
        ..setFloat(14, anim.errorTint);
      canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
    } else {
      final center = Offset(size.width / 2, size.height / 2);
      final rx = size.width * 0.42 * (1 + anim.squash * 0.1);
      final ry = size.height * 0.36 * (1 - anim.squash * 0.14);
      final rect = Rect.fromCenter(center: center, width: rx * 2, height: ry * 2);

      canvas.drawOval(
        rect,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(-0.35, -0.45),
            colors: [Color(0xFFFFFFFF), Color(0xFFD5DDE2)],
          ).createShader(rect),
      );

      final eyePaint = Paint()..color = const Color(0xFF0E1113);
      final eyeR = size.width * 0.042;
      final eyeY = center.dy - size.height * 0.02;
      final eyeOffsetX = size.width * 0.11;
      canvas.drawCircle(Offset(center.dx - eyeOffsetX, eyeY), eyeR, eyePaint);
      canvas.drawCircle(Offset(center.dx + eyeOffsetX, eyeY), eyeR, eyePaint);
    }

    if (anim.sleep > 0.35) {
      final alpha = ((anim.sleep - 0.35) / 0.65).clamp(0.0, 1.0);
      final labels = ['z', 'z', 'Z'];
      for (int i = 0; i < 3; i++) {
        final phase = (anim.time * 0.55 + i * 0.33) % 1.0;
        final fade = math.sin(phase * math.pi) * alpha;
        final dx = size.width * (0.64 + i * 0.08 + math.sin(phase * 4) * 0.02);
        final dy = size.height * (0.24 - phase * 0.22);
        final tp = TextPainter(
          text: TextSpan(
            text: labels[i],
            style: TextStyle(
              color: Color.fromRGBO(210, 235, 160, fade),
              fontSize: (size.width * (0.11 + i * 0.03)).clamp(9.0, 22.0),
              fontWeight: FontWeight.w800,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(dx, dy));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _JollyOrbPainter oldDelegate) => false;
}
