import 'dart:async';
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

/// Pure native FragmentProgram GLSL 3D Jolly orb with spring-physics poke & emotion states.
class JollyOrb extends StatefulWidget {
  const JollyOrb({
    super.key,
    this.state = JollyState.idle,
    this.audioLevel = 0.0,
    this.size = 64,
    this.onTap,
  });

  final JollyState state;
  final double audioLevel;
  final double size;
  final VoidCallback? onTap;

  @override
  State<JollyOrb> createState() => _JollyOrbState();
}

class _JollyOrbState extends State<JollyOrb> with SingleTickerProviderStateMixin {
  static ui.FragmentProgram? _cachedProgram;

  late final Ticker _ticker;
  ui.FragmentShader? _shader;
  double _time = 0.0;
  double _squash = 0.0;
  double _squashVel = 0.0;
  double _blink = 0.0;
  double _shake = 0.0;
  Duration _lastTick = Duration.zero;
  Timer? _blinkTimer;

  @override
  void initState() {
    super.initState();
    _loadShader();
    _ticker = createTicker(_onTick)..start();
    _scheduleBlink();
  }

  Future<void> _loadShader() async {
    try {
      _cachedProgram ??=
          await ui.FragmentProgram.fromAsset('shaders/jolly_orb.frag');
      if (mounted) {
        setState(() {
          _shader = _cachedProgram!.fragmentShader();
        });
      }
    } catch (_) {
      // Fallback painter handles software environments if shader fails to compile.
    }
  }

  void _scheduleBlink() {
    _blinkTimer?.cancel();
    final delayMs = 2600 + math.Random().nextInt(2600);
    _blinkTimer = Timer(Duration(milliseconds: delayMs), () {
      if (!mounted) return;
      _triggerBlink();
      _scheduleBlink();
    });
  }

  Future<void> _triggerBlink() async {
    if (widget.state == JollyState.hi || widget.state == JollyState.error) return;
    _blink = 1.0;
    await Future<void>.delayed(const Duration(milliseconds: 110));
    if (mounted) _blink = 0.0;
  }

  void _onTick(Duration elapsed) {
    final dt = _lastTick == Duration.zero
        ? 0.016
        : ((elapsed - _lastTick).inMicroseconds / 1000000.0).clamp(0.001, 0.05);
    _lastTick = elapsed;
    _time += dt;

    // Spring-damper physics for squishy jelly bounce
    double targetSquash = math.sin(_time * 2.4) * 0.06;
    if (widget.state == JollyState.hi) {
      targetSquash = math.sin(_time * 10.0) * 0.25;
    } else if (widget.state == JollyState.speaking) {
      targetSquash = (widget.audioLevel * 0.32) * math.sin(_time * 14.0);
    } else if (widget.state == JollyState.listening) {
      targetSquash = -widget.audioLevel * 0.14;
    }

    const stiffness = 140.0;
    const damping = 11.5;
    final force = (targetSquash - _squash) * stiffness;
    _squashVel = (_squashVel + force * dt) * math.exp(-damping * dt);
    _squash += _squashVel * dt;

    if (widget.state == JollyState.error) {
      _shake = math.sin(_time * 32.0) * 0.7;
    } else {
      _shake *= math.exp(-14.0 * dt);
    }

    if (mounted) {
      setState(() {});
    }
  }

  void _handleTap() {
    HapticFeedback.lightImpact();
    _squashVel += 4.2;
    widget.onTap?.call();
  }

  @override
  void didUpdateWidget(covariant JollyOrb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state != widget.state && widget.state == JollyState.hi) {
      _squashVel += 3.6;
    }
  }

  @override
  void dispose() {
    _blinkTimer?.cancel();
    _ticker.dispose();
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _handleTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: CustomPaint(
          painter: _JollyOrbPainter(
            shader: _shader,
            time: _time,
            audioLevel: widget.audioLevel.clamp(0.0, 1.0),
            stateIndex: widget.state.index.toDouble(),
            squash: _squash,
            blink: _blink,
            shake: _shake,
          ),
        ),
      ),
    );
  }
}

class _JollyOrbPainter extends CustomPainter {
  _JollyOrbPainter({
    required this.shader,
    required this.time,
    required this.audioLevel,
    required this.stateIndex,
    required this.squash,
    required this.blink,
    required this.shake,
  });

  final ui.FragmentShader? shader;
  final double time;
  final double audioLevel;
  final double stateIndex;
  final double squash;
  final double blink;
  final double shake;

  @override
  void paint(Canvas canvas, Size size) {
    if (shader != null) {
      shader!
        ..setFloat(0, size.width)
        ..setFloat(1, size.height)
        ..setFloat(2, time)
        ..setFloat(3, audioLevel)
        ..setFloat(4, stateIndex)
        ..setFloat(5, squash)
        ..setFloat(6, blink)
        ..setFloat(7, shake);
      canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
      return;
    }

    // Software fallback (used in widget tests without GPU shader support)
    final center = Offset(size.width / 2, size.height / 2);
    final rx = size.width * 0.42 * (1 + squash * 0.1);
    final ry = size.height * 0.36 * (1 - squash * 0.14);
    final rect = Rect.fromCenter(center: center, width: rx * 2, height: ry * 2);

    canvas.drawOval(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.45),
          colors: const [Color(0xFFFFFFFF), Color(0xFFD5DDE2)],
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
  bool shouldRepaint(covariant _JollyOrbPainter oldDelegate) => true;
}
