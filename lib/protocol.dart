// HeyTap / OPO earbud control protocol, as used by HeyMelody over RFCOMM
// (service UUID 0000079a-d102-11e1-9b23-00025b00a5a5).
//
// Frame layout (little-endian):
//   AA  LEN  00 00  CMD_lo CMD_hi  SEQ  PLEN_lo PLEN_hi  PAYLOAD...
// LEN = number of bytes after the LEN field. It is a base-128 varint, so frames
// longer than 127 bytes use two LEN bytes (e.g. "aa 83 01 ...").
// A reply uses the request's command with bit 0x8000 set and echoes its SEQ.

import 'dart:typed_data';

class Cmd {
  static const hello = 0x0100;
  static const touchGet = 0x0108; // payload 02 03 01
  static const touchSet = 0x0401; // payload 01 <side> <type_lo> <type_hi> <action>
  static const authRequest = 0x0500; // sent by the buds; answered natively (BudsLink.kt)
  static const status = 0x0204; // periodic status push from the buds
  static const reply = 0x8000;
}

class Frame {
  final int cmd;
  final int seq;
  final Uint8List payload;
  const Frame(this.cmd, this.seq, this.payload);

  String describe() =>
      'cmd=${hex16(cmd)} seq=${hex8(seq)} payload=[${hex(payload)}]';
}

Uint8List encodeFrame(int cmd, int seq, List<int> payload) {
  final len = 7 + payload.length;
  final lenBytes = len < 0x80 ? [len] : [(len & 0x7f) | 0x80, len >> 7];
  return Uint8List.fromList([
    0xAA,
    ...lenBytes,
    0x00,
    0x00,
    cmd & 0xff,
    (cmd >> 8) & 0xff,
    seq & 0xff,
    payload.length & 0xff,
    (payload.length >> 8) & 0xff,
    ...payload,
  ]);
}

/// Reassembles frames from the RFCOMM byte stream (reads can split or merge frames).
class FrameParser {
  final List<int> _buf = [];

  void reset() => _buf.clear();

  List<Frame> add(List<int> data) {
    _buf.addAll(data);
    final out = <Frame>[];
    while (true) {
      final start = _buf.indexOf(0xAA);
      if (start < 0) {
        _buf.clear();
        break;
      }
      if (start > 0) _buf.removeRange(0, start);
      if (_buf.length < 2) break;

      int len;
      int lenBytes;
      if (_buf[1] & 0x80 == 0) {
        len = _buf[1];
        lenBytes = 1;
      } else {
        if (_buf.length < 3) break;
        len = (_buf[1] & 0x7f) | (_buf[2] << 7);
        lenBytes = 2;
      }
      if (len < 7) {
        _buf.removeAt(0); // not a real frame start; resync
        continue;
      }
      final total = 1 + lenBytes + len;
      if (_buf.length < total) break;

      final o = 1 + lenBytes;
      final cmd = _buf[o + 2] | (_buf[o + 3] << 8);
      final seq = _buf[o + 4];
      final plen = _buf[o + 5] | (_buf[o + 6] << 8);
      if (plen != total - (o + 7)) {
        _buf.removeAt(0);
        continue;
      }
      out.add(Frame(cmd, seq, Uint8List.fromList(_buf.sublist(o + 7, total))));
      _buf.removeRange(0, total);
    }
    return out;
  }
}

// ---------------------------------------------------------------------------
// Touch controls
// ---------------------------------------------------------------------------

enum Side {
  left(0x01, 'Left'),
  right(0x02, 'Right');

  const Side(this.code, this.label);
  final int code;
  final String label;
}

class BudAction {
  final int code;
  final String label;
  const BudAction(this.code, this.label);
}

class BudActions {
  static const none = BudAction(0x00, 'None');
  static const playPause = BudAction(0x01, 'Play/Pause');
  static const voice = BudAction(0x03, 'Voice assistant'); // realme firmware uses 0x04
  static const voiceAlt = 0x04;
  static const previous = BudAction(0x05, 'Previous');
  static const next = BudAction(0x06, 'Next track');
  static const volume = BudAction(0x07, 'Volume control');
  static const noise = BudAction(0x08, 'Noise control');
  static const switchTrack = BudAction(0x0a, 'Switch track');
  static const game = BudAction(0x11, 'Game mode');

  static const all = [none, playPause, voice, previous, next, volume, noise, switchTrack, game];

  static String label(int? code) {
    if (code == null) return '—';
    if (code == voiceAlt) return voice.label;
    for (final a in all) {
      if (a.code == code) return a.label;
    }
    return 'Unknown (${hex8(code)})';
  }

  /// Terminal-style short name, e.g. "play/pause", "assistant".
  static String short(int? code) => switch (code) {
        null => '--',
        0x00 => 'off',
        0x01 => 'play/pause',
        0x03 || 0x04 => 'assistant',
        0x05 => 'prev',
        0x06 => 'next',
        0x07 => 'volume',
        0x08 => 'noise_ctl',
        0x0a => 'skip_track',
        0x11 => 'game_mode',
        _ => 'code_${hex8(code)}',
      };

  /// True when two codes mean the same thing (voice assistant has two codes).
  static bool same(int? a, int b) =>
      a == b || ((a == voice.code || a == voiceAlt) && (b == voice.code || b == voiceAlt));
}

/// A gesture slot. [type] is the 16-bit touch type (low byte 0x01 = "not on a call").
class Slot {
  final String id;
  final String label;
  final int type;
  final List<BudAction> options;
  final bool editable;
  const Slot(this.id, this.label, this.type, this.options, {this.editable = true});
}

/// The slots HeyMelody shows for the Nord Buds 4 under "When not on a call".
const slots = <Slot>[
  Slot('single', 'Single tap', 0x0101, [BudActions.none, BudActions.playPause]),
  Slot('double', 'Double tap', 0x0201, [
    BudActions.none, BudActions.playPause, BudActions.previous, BudActions.next, BudActions.voice, BudActions.game,
  ]),
  Slot('triple', 'Triple tap', 0x0301, [
    BudActions.none, BudActions.previous, BudActions.next, BudActions.voice, BudActions.game,
  ]),
  Slot('slide', 'Slide', 0x0501, [BudActions.none, BudActions.volume, BudActions.switchTrack]),
  Slot('hold', 'Touch and hold', 0x0401, [BudActions.noise], editable: false),
];

/// Current gesture → action table as reported by the buds (reply to 0x0108).
class TouchTable {
  /// key = side << 16 | type, value = action code
  final Map<int, int> raw;
  const TouchTable(this.raw);

  static int key(int side, int type) => (side << 16) | type;

  /// Parses the 0x8108 payload: status, count, then count × [side, type_lo, type_hi, action].
  factory TouchTable.parse(Uint8List p) {
    if (p.length < 2) throw const FormatException('touch table too short');
    if (p[0] != 0) throw FormatException('buds returned status ${p[0]}');
    final map = <int, int>{};
    for (var i = 2; i + 4 <= p.length; i += 4) {
      map[key(p[i], p[i + 1] | (p[i + 2] << 8))] = p[i + 3];
    }
    return TouchTable(map);
  }

  int? value(Side side, Slot slot) {
    final v = raw[key(side.code, slot.type)];
    if (v != null) return v;
    // A slide set to None is stored as separate up (0x0502) / down (0x0503) entries.
    if (slot.type == 0x0501) {
      final up = raw[key(side.code, 0x0502)];
      final down = raw[key(side.code, 0x0503)];
      if (up == 0 && down == 0) return 0;
      return up ?? down;
    }
    return null;
  }
}

List<int> touchSetPayload(Side side, Slot slot, int action) =>
    [0x01, side.code, slot.type & 0xff, (slot.type >> 8) & 0xff, action];

String hex8(int v) => '0x${v.toRadixString(16).padLeft(2, '0')}';
String hex16(int v) => '0x${v.toRadixString(16).padLeft(4, '0')}';
String hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join(' ');
