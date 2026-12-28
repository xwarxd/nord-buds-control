import 'dart:async';

import 'package:flutter/services.dart';

import 'protocol.dart';

class BudsException implements Exception {
  final String message;
  BudsException(this.message);
  @override
  String toString() => message;
}

class BondedDevice {
  final String name;
  final String address;
  const BondedDevice(this.name, this.address);
}

/// Result of asking Android to add a Quick Settings tile.
enum TileAddResult { added, alreadyAdded, declined, unsupported, failed }

/// Talks to the earbuds through the shared native link (BudsLink.kt).
class BudsClient {
  static const _method = MethodChannel('budctl/bt');
  static const _events = EventChannel('budctl/events');

  final void Function(String line)? onLog;
  final void Function()? onDisconnected;

  /// A Quick Settings tile changed the buds' settings.
  final void Function()? onChanged;

  BudsClient({this.onLog, this.onDisconnected, this.onChanged});

  final _parser = FrameParser();
  final _pending = <int, Completer<Frame>>{};
  StreamSubscription<dynamic>? _sub;
  int _seq = 0;
  bool connected = false;

  void listen() => _sub ??= _events.receiveBroadcastStream().listen(_onEvent);

  Future<bool> ensurePermission() async =>
      (await _method.invokeMethod<bool>('ensurePermission')) ?? false;

  Future<List<BondedDevice>> bondedDevices() async {
    try {
      final list = await _method.invokeListMethod<Map<dynamic, dynamic>>('bondedDevices') ?? [];
      return [for (final m in list) BondedDevice(m['name'] as String, m['address'] as String)];
    } on PlatformException catch (e) {
      throw BudsException(e.message ?? 'Could not list paired devices');
    }
  }

  Future<void> connect(String address) async {
    listen();
    _parser.reset();
    try {
      await _method.invokeMethod('connect', {'address': address});
    } on PlatformException catch (e) {
      throw BudsException(e.message ?? 'Connection failed');
    }
    connected = true;
    onLog?.call('link up');
    // Same opening message HeyMelody sends. Not required, so ignore a missing reply.
    try {
      await request(Cmd.hello, const []);
    } on BudsException catch (e) {
      onLog?.call('hello: $e');
    }
  }

  Future<void> disconnect() async {
    if (!connected) return;
    connected = false;
    _failAll('Disconnected');
    await _method.invokeMethod('disconnect');
    onLog?.call('link released');
  }

  Future<TouchTable> readTouch() async {
    final f = await request(Cmd.touchGet, const [0x02, 0x03, 0x01]);
    return TouchTable.parse(f.payload);
  }

  /// Sets one gesture. Returns true when the buds acknowledged with status 0.
  Future<bool> setTouch(Side side, Slot slot, BudAction action) async {
    var ok = await _set(side, slot, action.code);
    if (!ok && action.code == BudActions.voice.code) {
      ok = await _set(side, slot, BudActions.voiceAlt); // realme-style firmware
    }
    return ok;
  }

  Future<bool> _set(Side side, Slot slot, int code) async {
    final f = await request(Cmd.touchSet, touchSetPayload(side, slot, code));
    return f.payload.isNotEmpty && f.payload[0] == 0;
  }

  /// Pushes presets + device to the native side so the Quick Settings tiles can use them.
  Future<void> syncState({
    required String presetsJson,
    String? address,
    String? deviceName,
    String? active,
    required bool hasActive,
  }) async {
    try {
      await _method.invokeMethod('syncState', {
        'presets': presetsJson,
        'address': address,
        'deviceName': deviceName,
        'active': active,
        'hasActive': hasActive,
      });
    } on PlatformException catch (e) {
      onLog?.call('syncState failed: ${e.message}');
    }
  }

  /// Asks Android (13+) to add the preset tile. index 0 = the only tile.
  Future<TileAddResult> requestAddTile(int index, String label) async {
    try {
      final code = await _method.invokeMethod<int>('requestAddTile', {'index': index, 'label': label});
      return switch (code) {
        2 => TileAddResult.added,
        1 => TileAddResult.alreadyAdded,
        0 => TileAddResult.declined,
        _ => TileAddResult.failed,
      };
    } on PlatformException catch (e) {
      return e.code == 'unsupported' ? TileAddResult.unsupported : TileAddResult.failed;
    }
  }

  Future<Frame> request(int cmd, List<int> payload,
      {Duration timeout = const Duration(seconds: 3)}) async {
    if (!connected) throw BudsException('Not connected');
    final seq = _nextSeq();
    final key = _key(cmd | Cmd.reply, seq);
    final completer = Completer<Frame>();
    _pending[key] = completer;
    final bytes = encodeFrame(cmd, seq, payload);
    onLog?.call('tx ${hex(bytes)}');
    try {
      await _write(bytes);
      return await completer.future.timeout(timeout);
    } on TimeoutException {
      throw BudsException('No reply from the buds (${hex16(cmd)})');
    } finally {
      _pending.remove(key);
    }
  }

  void _onEvent(dynamic event) {
    final m = event as Map<dynamic, dynamic>;
    switch (m['t']) {
      case 'data':
        for (final f in _parser.add(m['d'] as Uint8List)) {
          _onFrame(f);
        }
      case 'closed':
        if (!connected) return;
        connected = false;
        _failAll('Connection closed');
        onLog?.call('link dropped');
        onDisconnected?.call();
      case 'changed':
        onLog?.call('quick settings tile applied a preset');
        onChanged?.call();
    }
  }

  void _onFrame(Frame f) {
    if (f.cmd != Cmd.status) onLog?.call('rx ${f.describe()}');
    final c = _pending[_key(f.cmd, f.seq)];
    if (c != null && !c.isCompleted) c.complete(f);
  }

  Future<void> _write(Uint8List bytes) async {
    try {
      await _method.invokeMethod('write', {'data': bytes});
    } on PlatformException catch (e) {
      throw BudsException(e.message ?? 'Write failed');
    }
  }

  void _failAll(String why) {
    for (final c in _pending.values) {
      if (!c.isCompleted) c.completeError(BudsException(why));
    }
    _pending.clear();
  }

  int _nextSeq() {
    _seq = (_seq % 0xBF) + 1; // 0x01..0xBF; native tiles use 0xC1..0xFE, buds use 0xFF
    return _seq;
  }

  static int _key(int cmd, int seq) => (cmd << 8) | seq;
}
