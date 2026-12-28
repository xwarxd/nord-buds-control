import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'controller.dart';
import 'theme.dart';

void snack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text('> $message')));
}

/// The app logo (">_" prompt + sound waves), drawn natively so it stays crisp.
class LogoMark extends StatelessWidget {
  final double size;
  final bool framed;
  const LogoMark({super.key, this.size = 34, this.framed = true});

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _LogoPainter(framed));
}

class _LogoPainter extends CustomPainter {
  final bool framed;
  _LogoPainter(this.framed);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 72; // geometry is the 18..90 crop of the 108-unit icon
    Offset p(double x, double y) => Offset((x - 18) * s, (y - 18) * s);
    if (framed) {
      final rr = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.width * 0.24));
      canvas.drawRRect(rr, Paint()..color = const Color(0xFF0A1630));
      canvas.drawRRect(
          rr,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = Term.lineHi);
    }
    Paint pen(Color c, double w) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = w * s
      ..color = c;
    final a = p(31, 40), b = p(45, 54), c = p(31, 68);
    canvas.drawPath(Path()
      ..moveTo(a.dx, a.dy)
      ..lineTo(b.dx, b.dy)
      ..lineTo(c.dx, c.dy), pen(Term.cyan, 7));
    canvas.drawLine(p(49, 68), p(60, 68), pen(Term.green, 7));
    const start = -50 * math.pi / 180, sweep = 100 * math.pi / 180;
    canvas.drawArc(Rect.fromCircle(center: p(61, 54), radius: 10 * s), start, sweep, false, pen(Term.cyan, 5));
    canvas.drawArc(Rect.fromCircle(center: p(61, 54), radius: 18 * s), start, sweep, false,
        pen(Term.cyan.withValues(alpha: 0.55), 5));
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.framed != framed;
}

class BlinkCursor extends StatefulWidget {
  final double height;
  const BlinkCursor({super.key, this.height = 16});
  @override
  State<BlinkCursor> createState() => _BlinkCursorState();
}

class _BlinkCursorState extends State<BlinkCursor> with SingleTickerProviderStateMixin {
  late final AnimationController _a =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _a,
        builder: (_, _) => Opacity(
          opacity: _a.value < 0.55 ? 1 : 0,
          child: Container(
            width: widget.height * 0.55,
            height: widget.height,
            margin: const EdgeInsets.only(left: 3),
            color: Term.cyan,
          ),
        ),
      );
}

class PulseDot extends StatefulWidget {
  final Color color;
  final bool pulse;
  const PulseDot({super.key, required this.color, this.pulse = false});
  @override
  State<PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<PulseDot> with SingleTickerProviderStateMixin {
  late final AnimationController _a =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _a,
        builder: (_, _) {
          final t = widget.pulse ? _a.value : 1.0;
          return Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.color.withValues(alpha: 0.35 + 0.65 * t),
              boxShadow: [BoxShadow(color: widget.color.withValues(alpha: 0.6 * t), blurRadius: 8)],
            ),
          );
        },
      );
}

/// Top bar: logo, "buds.ctl ~/path" prompt with cursor, link status and refresh.
class StatusHeader extends StatelessWidget {
  final BudsController c;
  final String path;
  const StatusHeader({super.key, required this.c, required this.path});

  @override
  Widget build(BuildContext context) {
    final (label, color, pulse) = switch (c.conn) {
      Conn.connected => ('LINKED', Term.green, false),
      Conn.connecting => ('LINKING', Term.amber, true),
      Conn.failed => ('ERROR', Term.red, false),
      Conn.idle => ('OFFLINE', Term.dim, false),
    };
    final working = c.conn == Conn.connecting || c.busy;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 6, 10),
          child: Row(
            children: [
              const LogoMark(size: 36),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text('buds.ctl',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Term.text)),
                        Flexible(
                          child: Text(' ~/$path',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 16, color: Term.cyan)),
                        ),
                        const BlinkCursor(),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        PulseDot(color: color, pulse: pulse),
                        const SizedBox(width: 7),
                        Text(label,
                            style: TextStyle(
                                fontSize: 11, letterSpacing: 1.6, fontWeight: FontWeight.w700, color: color)),
                        Expanded(
                          child: Text(
                            '  ${c.deviceName ?? 'no device'}',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11, color: Term.dim),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Reload from buds',
                onPressed: c.conn == Conn.connecting
                    ? null
                    : () async {
                        final err = await c.refresh();
                        if (err != null && context.mounted) snack(context, err.split('\n').first);
                      },
                icon: const Icon(Icons.sync, color: Term.dim),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 2,
          child: working
              ? const LinearProgressIndicator(minHeight: 2)
              : Container(color: Term.line),
        ),
      ],
    );
  }
}

/// Bordered terminal panel with a "// title" header.
class Panel extends StatelessWidget {
  final String title;
  final Widget child;
  final Widget? trailing;
  final Color? accent;
  final EdgeInsetsGeometry padding;
  const Panel({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
    this.accent,
    this.padding = const EdgeInsets.all(14),
  });

  @override
  Widget build(BuildContext context) {
    final edge = accent ?? Term.line;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      decoration: BoxDecoration(
        color: Term.surface,
        border: Border.all(color: edge),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: edge))),
            child: Row(
              children: [
                Text('// $title',
                    style: TextStyle(
                        fontSize: 12,
                        letterSpacing: 1.4,
                        fontWeight: FontWeight.w700,
                        color: accent ?? Term.cyan)),
                const Spacer(),
                ?trailing,
                if (trailing == null) const SizedBox(height: 32),
              ],
            ),
          ),
          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}

class ErrorPanel extends StatelessWidget {
  final BudsController c;
  final VoidCallback onPickDevice;
  const ErrorPanel({super.key, required this.c, required this.onPickDevice});

  @override
  Widget build(BuildContext context) => Panel(
        title: 'error',
        accent: Term.red,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(c.error ?? 'Unknown error', style: const TextStyle(color: Color(0xFFFFB3C0), height: 1.4)),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: c.address == null ? onPickDevice : c.connect,
              icon: const Icon(Icons.refresh, size: 18),
              label: Text(c.address == null ? 'PICK DEVICE' : 'RETRY'),
            ),
          ],
        ),
      );
}

/// Selectable option, styled as a terminal flag.
class TermChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  const TermChip({super.key, required this.label, required this.selected, this.onTap});

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Term.cyan : (onTap == null ? Term.faint : Term.text);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      decoration: BoxDecoration(
        color: selected ? Term.cyan.withValues(alpha: 0.12) : Term.bg,
        border: Border.all(color: selected ? Term.cyan : Term.line, width: selected ? 1.4 : 1),
        borderRadius: BorderRadius.circular(6),
        boxShadow: selected ? [BoxShadow(color: Term.cyan.withValues(alpha: 0.22), blurRadius: 14)] : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Text(
              selected ? '▸ $label' : label,
              style: TextStyle(fontSize: 13, color: fg, fontWeight: selected ? FontWeight.w700 : FontWeight.w500),
            ),
          ),
        ),
      ),
    );
  }
}

class SectionLabel extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionLabel(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
        child: Row(
          children: [
            Expanded(
              child: Text(text,
                  style: const TextStyle(fontSize: 11, letterSpacing: 1.3, color: Term.dim)),
            ),
            ?trailing,
          ],
        ),
      );
}
