import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/auth_provider.dart';
import '../../theme/app_theme.dart';

/// Opens the app like a vault after a PIN or biometric unlock: the lock turns inside a gold dial, then the
/// cover parts in a widening circle over the dashboard. Plays once per unlock, never with reduced motion.
class UnlockReveal extends ConsumerStatefulWidget {
  const UnlockReveal({super.key, required this.child});

  final Widget? child;

  static const duration = Duration(milliseconds: 1300);

  @override
  ConsumerState<UnlockReveal> createState() => _UnlockRevealState();
}

class _UnlockRevealState extends ConsumerState<UnlockReveal> with SingleTickerProviderStateMixin {
  // At 1 it is finished and nothing is drawn.
  late final _motion = AnimationController(vsync: this, duration: UnlockReveal.duration, value: 1);

  late final _fade = CurvedAnimation(parent: _motion, curve: const Interval(0, 0.1));
  late final _dial = CurvedAnimation(parent: _motion, curve: const Interval(0.05, 0.5, curve: Curves.easeInOutCubic));
  late final _open = CurvedAnimation(parent: _motion, curve: const Interval(0.55, 1, curve: Curves.easeInOutCubic));
  late final _zoom = Tween(begin: 0.94, end: 1.0).animate(_open);

  @override
  void dispose() {
    for (final curve in [_fade, _dial, _open]) {
      curve.dispose();
    }
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authProvider.select((s) => s.status), (was, now) {
      if (now != AuthStatus.authenticated) {
        _motion.value = 1; // locked again meanwhile
      } else if (was != now && !MediaQuery.disableAnimationsOf(context)) {
        _motion.forward(from: 0);
      }
    });
    final palette = AppPalette.of(context);
    final name = ref.watch(authProvider.select((s) => s.profile?.name));
    return Stack(
      textDirection: TextDirection.ltr,
      fit: StackFit.passthrough,
      children: [
        // Always in the tree, so that starting or ending the animation never rebuilds the app from nothing.
        ScaleTransition(scale: _zoom, child: widget.child ?? const SizedBox.shrink()),
        Positioned.fill(
          child: AnimatedBuilder(
            animation: _motion,
            builder: (context, _) {
              if (_motion.isCompleted) return const SizedBox.shrink();
              return AbsorbPointer(
                absorbing: _open.value == 0, // what is hidden cannot be tapped by accident
                child: ExcludeSemantics(
                  child: FadeTransition(
                    opacity: _fade,
                    child: CustomPaint(
                      key: const ValueKey('unlock-reveal'),
                      painter: _CoverPainter(palette, dial: _dial.value, open: _open.value),
                      child: Opacity(
                        opacity: (1 - _open.value * 3).clamp(0.0, 1.0),
                        child: _greeting(context, palette, name),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _greeting(BuildContext context, AppPalette palette, String? name) {
    final text = Theme.of(context).textTheme;
    final unlocked = _dial.value > 0.7;
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Transform.rotate(
            angle: math.sin(_dial.value * math.pi) * -0.35,
            child: Transform.scale(
              scale: 1 + 0.18 * math.sin(((_dial.value - 0.6) / 0.4).clamp(0.0, 1.0) * math.pi),
              child: Icon(unlocked ? Icons.lock_open_rounded : Icons.lock_rounded, size: 48, color: palette.gold),
            ),
          ),
          Align(
            alignment: const Alignment(0, 0.36),
            child: Opacity(
              opacity: _dial.value,
              child: Text(
                name == null ? 'Welcome back' : 'Welcome back, $name',
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: text.titleMedium,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The cover with a hole of the [open] share of the screen, and the dial turned by [dial].
class _CoverPainter extends CustomPainter {
  const _CoverPainter(this.palette, {required this.dial, required this.open});

  final AppPalette palette;
  final double dial, open;

  static const _radius = 64.0;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    final centre = area.center;
    final hole = open * (size.longestSide * 0.62 + _radius);
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(area)
        ..addOval(Rect.fromCircle(center: centre, radius: hole)),
      Paint()..color = palette.canvas,
    );

    final gold = palette.gold;
    final fading = 1 - open;
    final ring = math.max(_radius, hole);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(centre, ring, line..strokeWidth = 2..color = gold.withValues(alpha: 0.2 * fading));
    canvas.drawArc(Rect.fromCircle(center: centre, radius: ring), -math.pi / 2, dial * 2 * math.pi, false,
        line..strokeWidth = 4..color = gold.withValues(alpha: fading));

    // The notches of the dial turn with it.
    line.strokeWidth = 2;
    for (var notch = 0; notch < 24; notch++) {
      final angle = notch * math.pi / 12 + dial * math.pi / 2;
      final lit = notch / 24 <= dial;
      canvas.drawLine(
        centre + Offset.fromDirection(angle, ring + 12),
        centre + Offset.fromDirection(angle, ring + (notch % 6 == 0 ? 24 : 18)),
        line..color = gold.withValues(alpha: (lit ? 0.7 : 0.2) * fading),
      );
    }
  }

  @override
  bool shouldRepaint(_CoverPainter old) => old.dial != dial || old.open != open || old.palette != palette;
}
