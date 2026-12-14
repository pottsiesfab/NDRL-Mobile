import 'package:flutter/material.dart';

import '../features/practice_tree/tree_models.dart';

/// Realistic CNC-billet & red mushroom-cap drag racing transbrake switch.
/// Stays rock-solid (zero flickering or blinking) while held down during the tree sequence.
class TransbrakeButton extends StatelessWidget {
  const TransbrakeButton({
    super.key,
    required this.isPressed,
    required this.onPressDown,
    required this.onRelease,
    this.enabled = true,
  });

  final bool isPressed;
  final VoidCallback onPressDown;
  final VoidCallback onRelease;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: enabled ? (_) => onPressDown() : null,
      onPointerUp: enabled ? (_) => onRelease() : null,
      onPointerCancel: enabled ? (_) => onRelease() : null,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.45,
        child: SizedBox(
          width: 146,
          height: 146,
          child: CustomPaint(
            painter: _TransbrakeSwitchPainter(isPressed: isPressed && enabled),
            child: Center(
              child: Transform.translate(
                offset: Offset(0, (isPressed && enabled) ? 2.5 : 0),
                child: const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'TRANS',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.6,
                        shadows: [
                          Shadow(
                            color: Colors.black87,
                            offset: Offset(0, 1),
                            blurRadius: 2,
                          ),
                        ],
                      ),
                    ),
                    Text(
                      'BRAKE',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.6,
                        shadows: [
                          Shadow(
                            color: Colors.black87,
                            offset: Offset(0, 1),
                            blurRadius: 2,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TransbrakeSwitchPainter extends CustomPainter {
  const _TransbrakeSwitchPainter({required this.isPressed});

  final bool isPressed;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = size.width * 0.48;

    // 1. Subtle drop shadow under the billet mounting collar
    canvas.drawCircle(
      center.translate(0, 4),
      outerRadius,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.65)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );

    // 2. Brushed aluminum / CNC billet outer bezel ring
    final bezelPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFFE5E7EB),
          Color(0xFF9CA3AF),
          Color(0xFF4B5563),
          Color(0xFFD1D5DB),
        ],
        stops: [0.0, 0.35, 0.72, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: outerRadius));
    canvas.drawCircle(center, outerRadius, bezelPaint);

    // Outer metallic rim stroke
    canvas.drawCircle(
      center,
      outerRadius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = const Color(0xFF1F2937),
    );

    // 3. Recessed black anodized switch housing collar
    final collarRadius = outerRadius * 0.83;
    canvas.drawCircle(
      center,
      collarRadius,
      Paint()..color = const Color(0xFF121316),
    );

    // Subtle machined inner bevel highlight
    canvas.drawCircle(
      center,
      collarRadius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Colors.white.withValues(alpha: 0.16),
    );

    // 4. Red anodized mushroom-cap plunger
    final capRadius = outerRadius * (isPressed ? 0.69 : 0.72);
    final capCenter = center.translate(0, isPressed ? 2.5 : -1.0);

    // Plunger rim shadow inside collar
    canvas.drawCircle(
      center.translate(0, 2.5),
      outerRadius * 0.72,
      Paint()..color = Colors.black.withValues(alpha: 0.85),
    );

    // Glossy red mushroom cap gradient
    final capPaint = Paint()
      ..shader = RadialGradient(
        center: isPressed
            ? const Alignment(-0.15, -0.15)
            : const Alignment(-0.28, -0.32),
        radius: 0.95,
        colors: isPressed
            ? const [
                Color(0xFFDC2626),
                Color(0xFF991B1B),
                Color(0xFF5C0F0F),
              ]
            : const [
                Color(0xFFF87171),
                Color(0xFFDC2626),
                Color(0xFF7F1D1D),
              ],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(Rect.fromCircle(center: capCenter, radius: capRadius));
    canvas.drawCircle(capCenter, capRadius, capPaint);

    // Specular highlight arc across top of red cap
    final highlightRect = Rect.fromCircle(
      center: capCenter.translate(0, -capRadius * 0.06),
      radius: capRadius * 0.84,
    );
    canvas.drawArc(
      highlightRect,
      3.55,
      2.3,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = isPressed ? 1.5 : 2.4
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: isPressed ? 0.18 : 0.36),
    );
  }

  @override
  bool shouldRepaint(covariant _TransbrakeSwitchPainter oldDelegate) {
    return oldDelegate.isPressed != isPressed;
  }
}

/// Renders the drag-racing Christmas tree with:
/// - PRE-STAGE and STAGE crossbars with two bulbs side-by-side per lane
/// - Single bulbs extending out on left & right arms down the NDRL center mast
class DragTreeGraphic extends StatelessWidget {
  const DragTreeGraphic({
    super.key,
    required this.isLeftHanded,
    required this.leftLane,
    required this.rightLane,
    this.amberColor = const Color(0xFFF59E0B),
    this.greenColor = const Color(0xFF16A34A),
    this.redColor = const Color(0xFFB91C1C),
    this.goldColor = const Color(0xFFD1AC67),
    this.opponentLabel = 'OTHER',
  });

  final bool isLeftHanded;
  final LaneBulbState leftLane;
  final LaneBulbState rightLane;
  final Color amberColor;
  final Color greenColor;
  final Color redColor;
  final Color goldColor;
  final String opponentLabel;

  static const Color _mastBlack = Color(0xFF070708);
  static const Color _outlineWhite = Color(0xFFE5E7EB);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 172,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  isLeftHanded ? 'YOU' : opponentLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: isLeftHanded ? goldColor : Colors.white60,
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              const SizedBox(width: 24),
              Expanded(
                child: Text(
                  isLeftHanded ? opponentLabel : 'YOU',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: isLeftHanded ? Colors.white60 : goldColor,
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          _crossbarSection(
            label: 'PRE-STAGE',
            leftActive: leftLane.preStage,
            rightActive: rightLane.preStage,
          ),
          const SizedBox(height: 4),
          _crossbarSection(
            label: 'STAGE',
            leftActive: leftLane.anyStage,
            rightActive: rightLane.anyStage,
          ),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: _mastBlack,
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(8),
              ),
              border: Border.all(color: _outlineWhite.withValues(alpha: 0.35)),
            ),
            child: Column(
              children: [
                _armRow(
                  leftActive: leftLane.amber1,
                  rightActive: rightLane.amber1,
                  color: amberColor,
                  letter: 'N',
                ),
                const SizedBox(height: 5),
                _armRow(
                  leftActive: leftLane.amber2,
                  rightActive: rightLane.amber2,
                  color: amberColor,
                  letter: 'D',
                ),
                const SizedBox(height: 5),
                _armRow(
                  leftActive: leftLane.amber3,
                  rightActive: rightLane.amber3,
                  color: amberColor,
                  letter: 'R',
                ),
                const SizedBox(height: 5),
                _armRow(
                  leftActive: leftLane.green,
                  rightActive: rightLane.green,
                  color: greenColor,
                  letter: 'L',
                ),
                const SizedBox(height: 5),
                _armRow(
                  leftActive: leftLane.red,
                  rightActive: rightLane.red,
                  color: redColor,
                  letter: '',
                ),
              ],
            ),
          ),
          Container(
            width: 14,
            height: 12,
            decoration: const BoxDecoration(
              color: _mastBlack,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(4)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _crossbarSection({
    required String label,
    required bool leftActive,
    required bool rightActive,
  }) {
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 3),
          decoration: BoxDecoration(
            color: _mastBlack,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: _outlineWhite.withValues(alpha: 0.45)),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10,
              fontWeight: FontWeight.w900,
              fontStyle: FontStyle.italic,
              letterSpacing: 1.2,
            ),
          ),
        ),
        const SizedBox(height: 3),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                _bulb(active: leftActive, color: amberColor, size: 17),
                const SizedBox(width: 3),
                _bulb(active: leftActive, color: amberColor, size: 17),
              ],
            ),
            Container(width: 16, height: 17, color: _mastBlack),
            Row(
              children: [
                _bulb(active: rightActive, color: amberColor, size: 17),
                const SizedBox(width: 3),
                _bulb(active: rightActive, color: amberColor, size: 17),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _armRow({
    required bool leftActive,
    required bool rightActive,
    required Color color,
    required String letter,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _bulb(active: leftActive, color: color, size: 26),
        Container(width: 12, height: 6, color: const Color(0xFF27272A)),
        Container(
          width: 24,
          height: 26,
          alignment: Alignment.center,
          color: _mastBlack,
          child: Text(
            letter,
            style: TextStyle(
              color: goldColor,
              fontSize: 12,
              fontWeight: FontWeight.w900,
              fontStyle: FontStyle.italic,
            ),
          ),
        ),
        Container(width: 12, height: 6, color: const Color(0xFF27272A)),
        _bulb(active: rightActive, color: color, size: 26),
      ],
    );
  }

  Widget _bulb({
    required bool active,
    required Color color,
    required double size,
  }) {
    const offColor = Color(0xFF3F3F46);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: active ? color : offColor,
        border: Border.all(
          color: active ? Colors.white : _outlineWhite.withValues(alpha: 0.6),
          width: 1.5,
        ),
        boxShadow: active
            ? [
                BoxShadow(
                  color: color.withValues(alpha: 0.8),
                  blurRadius: 10,
                  spreadRadius: 1.5,
                ),
              ]
            : null,
      ),
    );
  }
}
