import 'package:flutter/material.dart';

import 'theme.dart';

/// Preset icons. Same geometry as res/drawable/ic_shape_*.xml (24-unit viewport),
/// so the app and the Quick Settings tile show identical shapes.
enum PresetShape {
  circle,
  square,
  triangle,
  diamond,
  pentagon,
  hexagon,
  star,
  plus;

  static PresetShape? byName(String? id) => values.where((s) => s.name == id).firstOrNull;
}

const _polys = <PresetShape, List<Offset>>{
  PresetShape.triangle: [Offset(12, 3.5), Offset(21, 19.5), Offset(3, 19.5)],
  PresetShape.diamond: [Offset(12, 2.5), Offset(21.5, 12), Offset(12, 21.5), Offset(2.5, 12)],
  PresetShape.pentagon: [
    Offset(12, 3), Offset(21.04, 9.56), Offset(17.58, 20.19), Offset(6.42, 20.19), Offset(2.96, 9.56),
  ],
  PresetShape.hexagon: [
    Offset(12, 2.5), Offset(20.23, 7.25), Offset(20.23, 16.75), Offset(12, 21.5), Offset(3.77, 16.75),
    Offset(3.77, 7.25),
  ],
  PresetShape.star: [
    Offset(12, 2.5), Offset(14.35, 9.26), Offset(21.51, 9.41), Offset(15.8, 13.74), Offset(17.88, 20.59),
    Offset(12, 16.5), Offset(6.12, 20.59), Offset(8.2, 13.74), Offset(2.49, 9.41), Offset(9.65, 9.26),
  ],
  PresetShape.plus: [
    Offset(9.5, 3), Offset(14.5, 3), Offset(14.5, 9.5), Offset(21, 9.5), Offset(21, 14.5), Offset(14.5, 14.5),
    Offset(14.5, 21), Offset(9.5, 21), Offset(9.5, 14.5), Offset(3, 14.5), Offset(3, 9.5), Offset(9.5, 9.5),
  ],
};

Path shapePath(PresetShape shape, double size) {
  final k = size / 24;
  switch (shape) {
    case PresetShape.circle:
      return Path()..addOval(Rect.fromCircle(center: Offset(12 * k, 12 * k), radius: 9 * k));
    case PresetShape.square:
      return Path()..addRRect(RRect.fromLTRBR(4 * k, 4 * k, 20 * k, 20 * k, Radius.circular(3 * k)));
    default:
      return Path()..addPolygon([for (final p in _polys[shape]!) p * k], true);
  }
}

/// Hollow (outlined) preset shape.
class ShapeIcon extends StatelessWidget {
  final PresetShape shape;
  final double size;
  final Color color;
  final bool glow;
  const ShapeIcon(this.shape, {super.key, this.size = 24, this.color = Term.cyan, this.glow = false});

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _ShapePainter(shape, color, glow));
}

class _ShapePainter extends CustomPainter {
  final PresetShape shape;
  final Color color;
  final bool glow;
  _ShapePainter(this.shape, this.color, this.glow);

  @override
  void paint(Canvas canvas, Size size) {
    final path = shapePath(shape, size.width);
    // Icon sizes match the tile's 2/24 stroke; big watermarks get a finer line.
    final stroke = size.width <= 48 ? size.width * 2 / 24 : size.width * 0.045;
    Paint pen(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeJoin = StrokeJoin.round;
    if (glow) {
      canvas.drawPath(
          path, pen(color.withValues(alpha: 0.6))..maskFilter = MaskFilter.blur(BlurStyle.normal, size.width * 0.12));
    }
    canvas.drawPath(path, pen(color));
  }

  @override
  bool shouldRepaint(_ShapePainter o) => o.shape != shape || o.color != color || o.glow != glow;
}

/// Row of selectable shapes. [taken] maps shapes already used to the preset using them.
class ShapePicker extends StatelessWidget {
  final PresetShape selected;
  final ValueChanged<PresetShape> onChanged;
  final Map<PresetShape, String> taken;
  const ShapePicker({super.key, required this.selected, required this.onChanged, this.taken = const {}});

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final s in PresetShape.values)
            Tooltip(
              message: taken[s] == null ? s.name : '${s.name} · used by ${taken[s]}',
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => onChanged(s),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 46,
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: s == selected ? Term.cyan.withValues(alpha: 0.12) : Term.bg,
                    border: Border.all(color: s == selected ? Term.cyan : Term.line, width: s == selected ? 1.5 : 1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: ShapeIcon(
                    s,
                    size: 22,
                    glow: s == selected,
                    color: s == selected ? Term.cyan : (taken[s] != null ? Term.faint : Term.dim),
                  ),
                ),
              ),
            ),
        ],
      );
}
