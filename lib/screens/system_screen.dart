import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../buds.dart';
import '../controller.dart';
import '../shapes.dart';
import '../theme.dart';
import '../widgets.dart';

/// Device link, Quick Settings tiles and the protocol console.
class SystemScreen extends StatelessWidget {
  final BudsController c;
  final VoidCallback onPickDevice;
  const SystemScreen({super.key, required this.c, required this.onPickDevice});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        StatusHeader(c: c, path: 'system'),
        const SizedBox(height: 6),
        _devicePanel(context),
        _tilesPanel(context),
        _consolePanel(context),
        const _About(),
      ],
    );
  }

  Widget _kv(String k, String v, {Color color = Term.text}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 74, child: Text(k, style: const TextStyle(color: Term.dim, fontSize: 12))),
            Expanded(child: Text(v, style: TextStyle(color: color, fontSize: 13))),
          ],
        ),
      );

  Widget _devicePanel(BuildContext context) {
    final (state, color) = switch (c.conn) {
      Conn.connected => ('linked', Term.green),
      Conn.connecting => ('linking…', Term.amber),
      Conn.failed => ('error', Term.red),
      Conn.idle => ('offline', Term.dim),
    };
    return Panel(
      title: 'device',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _kv('name', c.deviceName ?? '--'),
          _kv('mac', c.address ?? '--', color: Term.dim),
          _kv('link', state, color: color),
          _kv('channel', 'rfcomm · 0000079a-d102-…', color: Term.dim),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: c.conn == Conn.connecting || c.address == null ? null : c.connect,
                icon: const Icon(Icons.link, size: 16),
                label: const Text('RECONNECT'),
              ),
              OutlinedButton.icon(
                onPressed: c.connected ? c.disconnect : null,
                icon: const Icon(Icons.link_off, size: 16),
                label: const Text('RELEASE'),
              ),
              OutlinedButton.icon(
                onPressed: onPickDevice,
                icon: const Icon(Icons.headphones_outlined, size: 16),
                label: const Text('CHANGE'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'RELEASE hands the control channel back so HeyMelody can connect. '
            'The app also releases it whenever it goes to the background.',
            style: TextStyle(fontSize: 11, color: Term.faint, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _tilesPanel(BuildContext context) {
    final presets = c.presets;
    final active = c.activePreset;
    final i = active == null ? -1 : presets.indexOf(active);
    final next = presets.isEmpty ? null : presets[(i + 1) % presets.length];
    return Panel(
      title: 'quick settings',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'One tile in the pull-down Quick Settings panel. Each tap loads the next preset; '
            'its icon shows the active preset\'s shape.',
            style: TextStyle(fontSize: 12, color: Term.dim, height: 1.45),
          ),
          const SizedBox(height: 12),
          // Tile preview
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
            decoration: BoxDecoration(
              color: active != null ? Term.cyan.withValues(alpha: 0.10) : Term.bg,
              border: Border.all(color: active != null ? Term.cyan : Term.line),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                if (active != null)
                  ShapeIcon(active.shape, size: 24, color: Term.cyan, glow: true)
                else
                  const LogoMark(size: 24, framed: false),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(active?.name ?? (presets.isEmpty ? 'Buds presets' : 'Buds: custom'),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700, color: Term.text)),
                      Text(
                        presets.isEmpty ? 'Save one in the app' : 'Next: ${next!.name}',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, color: Term.dim),
                      ),
                    ],
                  ),
                ),
                FilledButton.icon(
                  onPressed: () => _addTile(context),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('ADD'),
                ),
              ],
            ),
          ),
          if (presets.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text('cycle order (reorder on the PRESETS tab):',
                style: TextStyle(fontSize: 11, color: Term.dim)),
            const SizedBox(height: 8),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 8,
              children: [
                for (final p in presets) ...[
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ShapeIcon(p.shape, size: 14, color: p == active ? Term.green : Term.cyan),
                      const SizedBox(width: 5),
                      Text(p.name,
                          style: TextStyle(fontSize: 12, color: p == active ? Term.green : Term.text)),
                    ],
                  ),
                  Text(p == presets.last ? '↺' : '→', style: const TextStyle(color: Term.faint)),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _addTile(BuildContext context) async {
    final r = await c.client.requestAddTile(0, 'Buds presets');
    if (!context.mounted) return;
    snack(
      context,
      switch (r) {
        TileAddResult.added => 'tile added to quick settings',
        TileAddResult.alreadyAdded => 'the tile is already in quick settings',
        TileAddResult.declined => 'tile not added',
        TileAddResult.unsupported =>
          'pull down quick settings → edit (pencil) → drag the "Buds presets" tile in',
        TileAddResult.failed => 'android refused — add it manually via quick settings → edit',
      },
    );
  }

  Widget _consolePanel(BuildContext context) => Panel(
        title: 'console',
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Copy',
              visualDensity: VisualDensity.compact,
              onPressed: () {
                Clipboard.setData(ClipboardData(text: c.logLines.join('\n')));
                snack(context, 'log copied');
              },
              icon: const Icon(Icons.copy, size: 16, color: Term.dim),
            ),
            IconButton(
              tooltip: 'Clear',
              visualDensity: VisualDensity.compact,
              onPressed: c.clearLog,
              icon: const Icon(Icons.delete_sweep_outlined, size: 18, color: Term.dim),
            ),
          ],
        ),
        child: Container(
          height: 260,
          decoration: BoxDecoration(color: Term.bg, borderRadius: BorderRadius.circular(6)),
          padding: const EdgeInsets.all(8),
          child: c.logLines.isEmpty
              ? const Text('_', style: TextStyle(color: Term.faint, fontSize: 11))
              : ListView.builder(
                  reverse: true,
                  itemCount: c.logLines.length,
                  itemBuilder: (_, i) {
                    final line = c.logLines[c.logLines.length - 1 - i];
                    final color = line.contains(' tx ')
                        ? Term.cyan
                        : line.contains(' rx ')
                            ? Term.green
                            : line.contains('error')
                                ? Term.red
                                : Term.dim;
                    return Text(line, style: TextStyle(fontSize: 10.5, height: 1.45, color: color));
                  },
                ),
        ),
      );
}

class _About extends StatelessWidget {
  const _About();

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.fromLTRB(16, 18, 16, 8),
        child: Row(
          children: [
            LogoMark(size: 44),
            SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('buds.ctl v1.2.1', style: TextStyle(fontWeight: FontWeight.w800, color: Term.text)),
                  SizedBox(height: 2),
                  Text('HeyTap control protocol over RFCOMM · no HeyMelody required',
                      style: TextStyle(fontSize: 11, color: Term.dim)),
                ],
              ),
            ),
          ],
        ),
      );
}
