import 'package:flutter/material.dart';

import '../controller.dart';
import '../presets.dart';
import '../shapes.dart';
import '../theme.dart';
import '../widgets.dart';

/// Shapes in use by presets other than [exclude], for the picker's hints.
Map<PresetShape, String> takenShapes(BudsController c, {Preset? exclude}) =>
    {for (final p in c.presets) if (p != exclude) p.shape: p.name};

Future<PresetShape?> pickShape(BuildContext context, BudsController c,
    {required PresetShape current, Preset? exclude}) {
  return showModalBottomSheet<PresetShape>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('// pick a shape',
                style: TextStyle(color: Term.cyan, fontWeight: FontWeight.w700, fontSize: 15)),
            const SizedBox(height: 4),
            const Text('shown on the card and on the Quick Settings tile',
                style: TextStyle(color: Term.dim, fontSize: 11)),
            const SizedBox(height: 14),
            ShapePicker(
              selected: current,
              taken: takenShapes(c, exclude: exclude),
              onChanged: (s) => Navigator.pop(ctx, s),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Save dialog: name + shape, with existing presets offered for overwrite.
/// Returns (name, shape) or null if cancelled.
Future<(String, PresetShape)?> promptSave(BuildContext context, BudsController c, {Preset? current}) {
  final ctrl = TextEditingController(text: current?.name ?? '');
  var shape = current?.shape ?? nextFreeShape(c.presets);
  return showDialog<(String, PresetShape)>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final name = ctrl.text.trim();
        final existing = c.presets.where((p) => p.name == name).firstOrNull;
        return AlertDialog(
          title: const Text('save as preset'),
          content: SizedBox(
            width: 380,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: ctrl,
                    autofocus: current == null,
                    textCapitalization: TextCapitalization.sentences,
                    maxLength: 24,
                    decoration: const InputDecoration(hintText: 'e.g. gym, calls, gaming', prefixText: '> '),
                    onChanged: (_) => setState(() {}),
                  ),
                  const Text('shape', style: TextStyle(fontSize: 11, color: Term.dim)),
                  const SizedBox(height: 8),
                  ShapePicker(
                    selected: shape,
                    taken: takenShapes(c, exclude: existing),
                    onChanged: (s) => setState(() => shape = s),
                  ),
                  if (c.presets.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    const Text('or overwrite:', style: TextStyle(fontSize: 11, color: Term.dim)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final p in c.presets)
                          TermChip(
                            label: p.name,
                            selected: p.name == name,
                            onTap: () => setState(() {
                              ctrl.text = p.name;
                              shape = p.shape;
                            }),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('CANCEL')),
            FilledButton(
              onPressed: name.isEmpty ? null : () => Navigator.pop(ctx, (name, shape)),
              child: Text(existing != null ? 'OVERWRITE' : 'SAVE'),
            ),
          ],
        );
      },
    ),
  );
}

/// Default tab: presets as large one-tap cards.
class PresetsScreen extends StatelessWidget {
  final BudsController c;
  final VoidCallback onOpenControls;
  final VoidCallback onPickDevice;
  const PresetsScreen({super.key, required this.c, required this.onOpenControls, required this.onPickDevice});

  @override
  Widget build(BuildContext context) {
    final n = c.presets.length;
    final wide = n <= 3;
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(child: StatusHeader(c: c, path: 'presets')),
        if (c.conn == Conn.failed)
          SliverToBoxAdapter(child: ErrorPanel(c: c, onPickDevice: onPickDevice)),
        if (n == 0)
          SliverFillRemaining(hasScrollBody: false, child: _Empty(onOpenControls: onOpenControls))
        else ...[
          SliverToBoxAdapter(
            child: SectionLabel('$n preset${n == 1 ? '' : 's'} · tap to load · hold for options'),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: wide ? 1 : 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: wide ? 2.05 : 0.84,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, i) => PresetCard(c: c, preset: c.presets[i], index: i, wide: wide),
                childCount: n,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  final VoidCallback onOpenControls;
  const _Empty({required this.onOpenControls});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('\$ ls ./presets', style: TextStyle(color: Term.cyan, fontSize: 15)),
            const SizedBox(height: 6),
            const Text('(empty)', style: TextStyle(color: Term.dim, fontSize: 15)),
            const SizedBox(height: 22),
            const Text(
              'Set up your gestures in the CONTROLS tab, then save them as a preset. '
              'Presets show up here as big one-tap buttons, and in Quick Settings.',
              style: TextStyle(color: Term.text, height: 1.5),
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: onOpenControls,
              icon: const Icon(Icons.tune, size: 18),
              label: const Text('OPEN CONTROLS'),
            ),
          ],
        ),
      );
}

class PresetCard extends StatelessWidget {
  final BudsController c;
  final Preset preset;
  final int index;
  final bool wide;
  const PresetCard({super.key, required this.c, required this.preset, required this.index, required this.wide});

  @override
  Widget build(BuildContext context) {
    final active = c.activePreset?.name == preset.name;
    final loading = c.applyingPreset == preset.name;
    final maps = preset.mappings();
    final maxLines = wide ? 3 : 5;
    final edge = active ? Term.green : (loading ? Term.cyan : Term.line);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        boxShadow: active ? [BoxShadow(color: Term.green.withValues(alpha: 0.16), blurRadius: 22)] : null,
      ),
      child: Material(
        color: active ? const Color(0xFF06150F) : Term.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: edge, width: active || loading ? 1.5 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          splashColor: Term.cyan.withValues(alpha: 0.12),
          onTap: () async {
            if (!c.connected) {
              snack(context, 'not linked to the buds');
              return;
            }
            if (c.busy) return;
            final msg = await c.applyPreset(preset);
            if (context.mounted) snack(context, msg);
          },
          onLongPress: () => _menu(context),
          child: Stack(
            children: [
              // Big faint shape watermark.
              Positioned(
                right: -14,
                bottom: -14,
                child: ShapeIcon(
                  preset.shape,
                  size: wide ? 130 : 96,
                  color: (active ? Term.green : Term.cyan).withValues(alpha: 0.06),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        ShapeIcon(preset.shape, size: wide ? 26 : 22, color: active ? Term.green : Term.cyan, glow: active),
                        const SizedBox(width: 10),
                        Text('[${(index + 1).toString().padLeft(2, '0')}]',
                            style: const TextStyle(color: Term.dim, fontSize: 12, fontWeight: FontWeight.w700)),
                        const Spacer(),
                        if (active) _Tag(wide ? '● LIVE' : '●', Term.green),
                        if (loading)
                          const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2)),
                      ],
                    ),
                    // Name + gesture list sit at the bottom and clip (never overflow) if space runs out.
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            preset.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: wide ? 28 : 22,
                              height: 1.15,
                              fontWeight: FontWeight.w800,
                              color: active ? Term.green : Term.text,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Flexible(
                            child: ListView(
                              shrinkWrap: true,
                              padding: EdgeInsets.zero,
                              physics: const NeverScrollableScrollPhysics(),
                              children: [
                                if (maps.isEmpty)
                                  const Text('all gestures off', style: TextStyle(fontSize: 11, color: Term.dim)),
                                for (final (side, slot, action) in maps.take(maxLines))
                                  Text.rich(
                                    TextSpan(children: [
                                      TextSpan(text: '$side.', style: const TextStyle(color: Term.faint)),
                                      TextSpan(text: slot, style: const TextStyle(color: Term.dim)),
                                      const TextSpan(text: ' → ', style: TextStyle(color: Term.faint)),
                                      TextSpan(
                                          text: action, style: TextStyle(color: active ? Term.green : Term.cyan)),
                                    ]),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11, height: 1.45),
                                  ),
                                if (maps.length > maxLines)
                                  Text('+${maps.length - maxLines} more',
                                      style: const TextStyle(fontSize: 11, color: Term.faint, height: 1.45)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (loading)
                const Positioned(left: 0, right: 0, bottom: 0, child: LinearProgressIndicator(minHeight: 3)),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _menu(BuildContext context) async {
    final last = c.presets.length - 1;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Row(
                children: [
                  ShapeIcon(preset.shape, size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('// ${preset.name}',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Term.cyan, fontWeight: FontWeight.w700, fontSize: 15)),
                  ),
                ],
              ),
            ),
            _item(ctx, 'shape', Icons.category_outlined, 'change shape'),
            _item(ctx, 'rename', Icons.edit_outlined, 'rename'),
            _item(ctx, 'overwrite', Icons.save_outlined, 'overwrite with current buds setup'),
            if (index > 0) _item(ctx, 'up', Icons.arrow_upward, 'move up'),
            if (index < last) _item(ctx, 'down', Icons.arrow_downward, 'move down'),
            _item(ctx, 'delete', Icons.delete_outline, 'delete', color: Term.red),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!context.mounted || choice == null) return;
    switch (choice) {
      case 'shape':
        final shape = await pickShape(context, c, current: preset.shape, exclude: preset);
        if (shape != null && shape != preset.shape) await c.setShape(preset, shape);
      case 'rename':
        final name = await promptName(context, title: 'rename preset', initial: preset.name, action: 'RENAME');
        if (name == null || name == preset.name) return;
        if (c.presets.any((p) => p.name == name)) {
          if (context.mounted) snack(context, '"$name" already exists');
          return;
        }
        await c.rename(preset, name);
      case 'overwrite':
        if (c.table == null) {
          snack(context, 'not linked to the buds');
          return;
        }
        await c.overwriteWithCurrent(preset);
        if (context.mounted) snack(context, '${preset.name} updated');
      case 'up':
        await c.move(preset, -1);
      case 'down':
        await c.move(preset, 1);
      case 'delete':
        final yes = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('rm ${preset.name}?'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('CANCEL')),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Term.red),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('DELETE'),
              ),
            ],
          ),
        );
        if (yes == true) await c.delete(preset);
    }
  }

  Widget _item(BuildContext ctx, String value, IconData icon, String label, {Color? color}) => ListTile(
        leading: Icon(icon, color: color ?? Term.cyan),
        title: Text(label, style: TextStyle(color: color ?? Term.text)),
        onTap: () => Navigator.pop(ctx, value),
      );
}

class _Tag extends StatelessWidget {
  final String text;
  final Color color;
  const _Tag(this.text, this.color);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          border: Border.all(color: color.withValues(alpha: 0.6)),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(text,
            style: TextStyle(fontSize: 10, letterSpacing: 1.2, fontWeight: FontWeight.w700, color: color)),
      );
}

/// Shared name prompt. Returns the trimmed name, or null if cancelled.
Future<String?> promptName(
  BuildContext context, {
  required String title,
  String initial = '',
  String action = 'SAVE',
  List<String> suggestions = const [],
}) {
  final ctrl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final name = ctrl.text.trim();
        final overwrite = suggestions.contains(name);
        return AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: ctrl,
                  autofocus: true,
                  textCapitalization: TextCapitalization.sentences,
                  maxLength: 24,
                  decoration: const InputDecoration(hintText: 'e.g. gym, calls, gaming', prefixText: '> '),
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (v) {
                    if (v.trim().isNotEmpty) Navigator.pop(ctx, v.trim());
                  },
                ),
                if (suggestions.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  const Text('or overwrite:', style: TextStyle(fontSize: 11, color: Term.dim)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final s in suggestions)
                        TermChip(
                          label: s,
                          selected: s == name,
                          onTap: () => setState(() => ctrl.text = s),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('CANCEL')),
            FilledButton(
              onPressed: name.isEmpty ? null : () => Navigator.pop(ctx, name),
              child: Text(overwrite ? 'OVERWRITE' : action),
            ),
          ],
        );
      },
    ),
  );
}
