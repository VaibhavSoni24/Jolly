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
  lookingAtUser,
  sleeping,
}

class _JollyAnimData extends ChangeNotifier {
  ui.FragmentShader? shader;
  double time = 0.0;
  double audioLevel = 0.0;
  double stateIndex = 0.0;
  double squash = 0.0;
  double blink = 0.0;
  double shake = 0.0;
  double eyeX = 0.0;
  double eyeY = 0.0;
  double sleep = 0.0;

  void notify() => notifyListeners();
}

/// Optimized pure-native GLSL 3D Jolly orb with zero-rebuild repainting and cute random idle moods.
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
  double _targetEyeX = 0.0;
  double _targetEyeY = 0.0;
  double _targetSleep = 0.0;
  _JollyIdleMood _mood = _JollyIdleMood.normal;

  Duration _lastTick = Duration.zero;
  Timer? _blinkTimer;
  Timer? _moodTimer;

  @override
  void initState() {
    super.initState();
    _anim.stateIndex = widget.state.index.toDouble();
    _anim.audioLevel = widget.audioLevel;
    widget.audioLevelListenable?.addListener(_onAudioLevelChanged);
    _loadShader();
    _ticker = createTicker(_onTick)..start();
    _scheduleBlink();
    _scheduleRandomMood();
  }

  void _onAudioLevelChanged() {
    _anim.audioLevel =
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
    final delayMs = 2400 + _rng.nextInt(2800);
    _blinkTimer = Timer(Duration(milliseconds: delayMs), () async {
      if (!mounted) return;
      if (widget.state != JollyState.hi &&
          widget.state != JollyState.error &&
          _mood != _JollyIdleMood.sleeping) {
        _anim.blink = 1.0;
        await Future<void>.delayed(const Duration(milliseconds: 110));
        if (mounted) _anim.blink = 0.0;
      }
      _scheduleBlink();
    });
  }

  void _scheduleRandomMood() {
    _moodTimer?.cancel();
    final delaySec = 5 + _rng.nextInt(6);
    _moodTimer = Timer(Duration(seconds: delaySec), () {
      if (!mounted) return;
      if (widget.state == JollyState.idle) {
        final next = _JollyIdleMood.values[_rng.nextInt(_JollyIdleMood.values.length)];
        _mood = next;
        switch (next) {
          case _JollyIdleMood.normal:
            _targetEyeX = 0.0;
            _targetEyeY = 0.0;
            _targetSleep = 0.0;
          case _JollyIdleMood.lookingLeft:
            _targetEyeX = -0.055;
            _targetEyeY = -0.01;
            _targetSleep = 0.0;
          case _JollyIdleMood.lookingAtUser:
            _targetEyeX = 0.0;
            _targetEyeY = 0.025;
            _targetSleep = 0.0;
          case _JollyIdleMood.sleeping:
            _targetEyeX = 0.0;
            _targetEyeY = -0.02;
            _targetSleep = 1.0;
        }
      } else {
        _mood = _JollyIdleMood.normal;
        _targetEyeX = 0.0;
        _targetEyeY = 0.0;
        _targetSleep = 0.0;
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
    _anim.stateIndex = widget.state.index.toDouble();

    // Gentle breathing squish (grounded, no floating)
    final breathSpeed = _mood == _JollyIdleMood.sleeping ? 1.3 : 2.3;
    final breathAmp = _mood == _JollyIdleMood.sleeping ? 0.08 : 0.045;
    double targetSquash = math.sin(_anim.time * breathSpeed) * breathAmp;

    if (widget.state == JollyState.hi) {
      targetSquash = math.sin(_anim.time * 10.0) * 0.24;
    } else if (widget.state == JollyState.speaking) {
      targetSquash = (_anim.audioLevel * 0.30) * math.sin(_anim.time * 14.0);
    } else if (widget.state == JollyState.listening) {
      targetSquash = -_anim.audioLevel * 0.14;
    }

    const stiffness = 140.0;
    const damping = 12.0;
    final force = (targetSquash - _anim.squash) * stiffness;
    _squashVel = (_squashVel + force * dt) * math.exp(-damping * dt);
    _anim.squash += _squashVel * dt;

    // Smooth eye gaze & sleep transitions
    final lerpFactor = 1.0 - math.exp(-6.0 * dt);
    if (widget.state == JollyState.thinking) {
      _anim.eyeX = math.sin(_anim.time * 2.0) * 0.045;
      _anim.eyeY = math.cos(_anim.time * 1.4) * 0.025;
      _anim.sleep = 0.0;
    } else if (widget.state != JollyState.idle) {
      _anim.eyeX += (0.0 - _anim.eyeX) * lerpFactor;
      _anim.eyeY += (0.0 - _anim.eyeY) * lerpFactor;
      _anim.sleep += (0.0 - _anim.sleep) * lerpFactor;
    } else {
      _anim.eyeX += (_targetEyeX - _anim.eyeX) * lerpFactor;
      _anim.eyeY += (_targetEyeY - _anim.eyeY) * lerpFactor;
      _anim.sleep += (_targetSleep - _anim.sleep) * lerpFactor;
    }

    if (widget.state == JollyState.error) {
      _anim.shake = math.sin(_anim.time * 32.0) * 0.7;
    } else {
      _anim.shake *= math.exp(-14.0 * dt);
    }

    // Repaint only the canvas, zero widget rebuilds!
    _anim.notify();
  }

  void _handleTap() {
    HapticFeedback.lightImpact();
    _mood = _JollyIdleMood.normal;
    _targetSleep = 0.0;
    _targetEyeX = 0.0;
    _targetEyeY = 0.0;
    _squashVel += 4.2;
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
      _anim.audioLevel = widget.audioLevel.clamp(0.0, 1.0);
    }
    if (oldWidget.state != widget.state && widget.state == JollyState.hi) {
      _squashVel += 3.6;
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
    final shader = anim.shader;
    if (shader != null) {
      shader
        ..setFloat(0, size.width)
        ..setFloat(1, size.height)
        ..setFloat(2, anim.time)
        ..setFloat(3, anim.audioLevel)
        ..setFloat(4, anim.stateIndex)
        ..setFloat(5, anim.squash)
        ..setFloat(6, anim.blink)
        ..setFloat(7, anim.shake)
        ..setFloat(8, anim.eyeX)
        ..setFloat(9, anim.eyeY)
        ..setFloat(10, anim.sleep);
      canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
      return;
    }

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

  @override
  bool shouldRepaint(covariant _JollyOrbPainter oldDelegate) => false;
}
