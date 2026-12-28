// Protocol tests against bytes captured from HeyMelody <-> Nord Buds 4.
import 'dart:convert';
import 'dart:typed_data';

import 'package:budctl/presets.dart';
import 'package:budctl/protocol.dart';
import 'package:budctl/shapes.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List h(String s) =>
    Uint8List.fromList(s.split(' ').where((x) => x.isNotEmpty).map((x) => int.parse(x, radix: 16)).toList());

void main() {
  test('encodes the exact frame HeyMelody sent for "left single tap -> None"', () {
    final f = encodeFrame(Cmd.touchSet, 0x70, touchSetPayload(Side.left, slots[0], BudActions.none.code));
    expect(hex(f), 'aa 0c 00 00 01 04 70 05 00 01 01 01 01 00');
  });

  test('encodes left slide -> Volume control like HeyMelody', () {
    final slide = slots.firstWhere((s) => s.id == 'slide');
    final f = encodeFrame(Cmd.touchSet, 0x76, touchSetPayload(Side.left, slide, BudActions.volume.code));
    expect(hex(f), 'aa 0c 00 00 01 04 76 05 00 01 01 01 05 07');
  });

  test('encodes the touch table request', () {
    expect(hex(encodeFrame(Cmd.touchGet, 0x6f, const [2, 3, 1])), 'aa 0a 00 00 08 01 6f 03 00 02 03 01');
  });

  test('parses frames split and merged across reads, skipping junk', () {
    final p = FrameParser();
    expect(p.add(h('00 13 aa 08 00 00 01 84')), isEmpty);
    final frames = p.add(h('70 01 00 00 aa 08 00 00 0f 84 62 01 00 00'));
    expect(frames.length, 2);
    expect(frames[0].cmd, 0x8401);
    expect(frames[0].seq, 0x70);
    expect(frames[0].payload, [0]);
    expect(frames[1].cmd, 0x840f);
  });

  test('parses a long frame with a two-byte length', () {
    final payload = List<int>.generate(124, (i) => i & 0xff);
    final bytes = h('aa 83 01 00 00 2f 01 61 7c 00') + payload;
    final frames = FrameParser().add(bytes);
    expect(frames.single.cmd, 0x012f);
    expect(frames.single.seq, 0x61);
    expect(frames.single.payload.length, 124);
    // and the encoder produces the same header
    expect(hex(encodeFrame(0x012f, 0x61, payload).sublist(0, 10)), 'aa 83 01 00 00 2f 01 61 7c 00');
  });

  // Table the buds reported at 20:04:50 (after the capture session).
  const entries = [
    '01 01 01 00', '01 01 02 00', '01 01 03 00', '01 01 04 08', '01 01 06 00', '01 01 05 07',
    '02 01 01 00', '02 01 02 00', '02 01 03 00', '02 01 04 08', '02 01 06 00', '02 02 05 00', '02 03 05 00',
    '01 06 02 00', '01 06 03 00', '01 06 06 00', '02 06 02 00', '02 06 03 00', '02 06 06 00',
  ];
  final tablePayload = h('00 13 ${entries.join(' ')}');

  test('parses the touch table and matches what HeyMelody showed', () {
    final t = TouchTable.parse(tablePayload);
    Slot s(String id) => slots.firstWhere((x) => x.id == id);
    expect(t.value(Side.left, s('single')), 0);
    expect(t.value(Side.left, s('slide')), BudActions.volume.code); // "Volume control"
    expect(t.value(Side.left, s('hold')), BudActions.noise.code);
    expect(t.value(Side.right, s('slide')), 0); // stored as up/down entries -> "None"
    expect(t.value(Side.right, s('double')), 0);
  });

  test('preset diff only touches slots that differ', () {
    final t = TouchTable.parse(tablePayload);
    final p = Preset('x', {
      Preset.slotKey(Side.left, slots[1]): BudActions.playPause.code,
      Preset.slotKey(Side.left, slots[3]): BudActions.volume.code, // already set
    });
    final d = p.diff(t);
    expect(d.length, 1);
    expect(d.single.$2.id, 'double');
    expect(d.single.$3.code, BudActions.playPause.code);
  });

  test('preset built from the captured table lists only active gestures, round-trips JSON', () {
    final p = Preset.fromTable('desk', TouchTable.parse(tablePayload));
    expect(p.mappings(), [('L', 'slide', 'volume')]);
    final back = Preset.fromJson(jsonDecode(encodePresets([p]))[0] as Map<String, dynamic>);
    expect(back.values, p.values);
    expect(back.diff(TouchTable.parse(tablePayload)), isEmpty);
  });

  test('shapes: saved with the preset, and old presets without one get distinct shapes', () {
    final star = Preset('a', const {'1:513': 1}, shape: PresetShape.star);
    expect(decodePresets(encodePresets([star])).single.shape, PresetShape.star);
    expect(jsonDecode(encodePresets([star]))[0]['icon'], 'star'); // what the native tile reads

    // v1.1 format (no "icon" field)
    const legacy = '[{"name":"x","values":{}},{"name":"y","values":{}},{"name":"z","values":{}}]';
    final shapes = decodePresets(legacy).map((p) => p.shape).toList();
    expect(shapes, [PresetShape.circle, PresetShape.square, PresetShape.triangle]);

    expect(nextFreeShape([star, Preset('b', const {})]), PresetShape.square); // circle + star taken
  });

  test('every shape builds a path inside its box', () {
    for (final s in PresetShape.values) {
      final b = shapePath(s, 48).getBounds();
      expect(b.left >= 0 && b.top >= 0 && b.right <= 48 && b.bottom <= 48, isTrue, reason: s.name);
      expect(b.width > 30 && b.height > 30, isTrue, reason: s.name);
    }
  });
}
