import 'package:flutter/material.dart';

import '../controller.dart';
import '../presets.dart';
import '../protocol.dart';
import '../theme.dart';
import '../widgets.dart';
import '../shapes.dart';
import 'presets_screen.dart' show promptSave;

/// Live gesture editor: changes apply to the buds instantly; save the result as a preset.
class ControlsScreen extends StatefulWidget {
  final BudsController c;
  final VoidCallback onPickDevice;
  const ControlsScreen({super.key, required this.c, required this.onPickDevice});

  @override
  State<ControlsScreen> createState() => _ControlsScreenState();
}

class _ControlsScreenState extends State<ControlsScreen> {
  Side _side = Side.left;

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final table = c.table;
    return Column(
      children: [
        StatusHeader(c: c, path: 'controls'),
        if (c.conn == Conn.failed) ErrorPanel(c: c, onPickDevice: widget.onPickDevice),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
          child: _SideToggle(side: _side, onChanged: (s) => setState(() => _side = s)),
        ),
        Expanded(
          child: table == null
              ? Center(
                  child: Text(
                    c.conn == Conn.connecting ? 'reading gestures from buds…' : 'not linked to the buds',
                    style: const TextStyle(color: Term.dim),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(bottom: 6),
                      child: Text('changes apply to the buds instantly',
                          style: TextStyle(fontSize: 11, color: Term.faint, letterSpacing: 0.6)),
                    ),
                    for (final slot in slots) _SlotBlock(c: c, table: table, side: _side, slot: slot),
                  ],
                ),
        ),
        _saveBar(c),
      ],
    );
  }

  Widget _saveBar(BudsController c) {
    final active = c.activePreset;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: const BoxDecoration(
        color: Term.surface,
        border: Border(top: BorderSide(color: Term.line)),
      ),
      child: Row(
        children: [
          if (active != null) ...[
            ShapeIcon(active.shape, size: 22, color: Term.green, glow: true),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('current setup', style: TextStyle(fontSize: 10, letterSpacing: 1.2, color: Term.dim)),
                const SizedBox(height: 2),
                Text(
                  c.table == null ? '--' : (active != null ? '= ${active.name}' : 'unsaved'),
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: active != null ? Term.green : Term.amber,
                  ),
                ),
              ],
            ),
          ),
          FilledButton.icon(
            onPressed: c.table == null || c.busy
                ? null
                : () async {
                    final r = await promptSave(context, c, current: active);
                    if (r == null) return;
                    final (name, shape) = r;
                    await c.saveCurrent(name, shape);
                    if (mounted) snack(context, 'saved → $name');
                  },
            icon: const Icon(Icons.save_alt, size: 18),
            label: const Text('SAVE PRESET'),
          ),
        ],
      ),
    );
  }
}

class _SlotBlock extends StatelessWidget {
  final BudsController c;
  final TouchTable table;
  final Side side;
  final Slot slot;
  const _SlotBlock({required this.c, required this.table, required this.side, required this.slot});

  @override
  Widget build(BuildContext context) {
    final current = table.value(side, slot);
    final busy = c.busySlots.contains(Preset.slotKey(side, slot));
    final enabled = c.connected && !busy && c.applyingPreset == null;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: Term.surface,
        border: Border.all(color: Term.line),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('// ${slotTag(slot)}',
                  style: const TextStyle(color: Term.cyan, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(slot.label.toLowerCase(),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Term.faint, fontSize: 11)),
              ),
              const SizedBox(width: 8),
              if (busy)
                const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
              else
                Text('= ${BudActions.short(current)}',
                    style: TextStyle(
                        fontSize: 11, color: (current ?? 0) == 0 ? Term.dim : Term.green, fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 10),
          if (!slot.editable)
            const Text('cycles noise modes · pick the modes in HeyMelody',
                style: TextStyle(fontSize: 12, color: Term.dim))
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final a in slot.options)
                  TermChip(
                    label: BudActions.short(a.code),
                    selected: BudActions.same(current, a.code),
                    onTap: enabled && !BudActions.same(current, a.code)
                        ? () async {
                            final err = await c.applySlot(side, slot, a);
                            if (err != null && context.mounted) snack(context, err);
                          }
                        : null,
                  ),
                if (current != null && !slot.options.any((a) => BudActions.same(current, a.code)))
                  TermChip(label: BudActions.short(current), selected: true),
              ],
            ),
        ],
      ),
    );
  }
}

class _SideToggle extends StatelessWidget {
  final Side side;
  final ValueChanged<Side> onChanged;
  const _SideToggle({required this.side, required this.onChanged});

  @override
  Widget build(BuildContext context) => Container(
        height: 50,
        decoration: BoxDecoration(
          color: Term.surface,
          border: Border.all(color: Term.lineHi),
          borderRadius: BorderRadius.circular(10),
        ),
        padding: const EdgeInsets.all(4),
        child: Row(
          children: [
            for (final s in Side.values)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(s),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: s == side ? Term.cyan.withValues(alpha: 0.14) : Colors.transparent,
                      border: Border.all(color: s == side ? Term.cyan : Colors.transparent),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(
                      s == Side.left ? '◀  LEFT BUD' : 'RIGHT BUD  ▶',
                      style: TextStyle(
                        fontSize: 13,
                        letterSpacing: 1.6,
                        fontWeight: FontWeight.w800,
                        color: s == side ? Term.cyan : Term.dim,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
}
