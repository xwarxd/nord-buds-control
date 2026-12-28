import 'package:flutter/foundation.dart';

import 'buds.dart';
import 'presets.dart';
import 'protocol.dart';
import 'shapes.dart';

enum Conn { idle, connecting, connected, failed }

/// App state shared by all tabs.
class BudsController extends ChangeNotifier {
  late final BudsClient client = BudsClient(
    onLog: _log,
    onDisconnected: () {
      conn = Conn.idle;
      _notify();
    },
    onChanged: () {
      if (connected) refresh();
    },
  );

  Store? store;
  Conn conn = Conn.idle;
  String? error;
  TouchTable? table;
  List<Preset> presets = [];
  final Set<String> busySlots = {};
  String? applyingPreset;
  final List<String> logLines = [];
  bool _disposed = false;

  String? get address => store?.address;
  String? get deviceName => store?.deviceName;
  bool get connected => conn == Conn.connected;
  bool get busy => applyingPreset != null || busySlots.isNotEmpty;

  Preset? get activePreset {
    final t = table;
    if (t == null) return null;
    for (final p in presets) {
      if (p.diff(t).isEmpty) return p;
    }
    return null;
  }

  // ---------------------------------------------------------------------------

  Future<void> start() async {
    client.listen();
    store = await Store.open();
    presets = store!.presets;
    _notify();
    await _sync();
    if (!await client.ensurePermission()) {
      _fail('Bluetooth permission denied. The app needs "Nearby devices" to talk to your earbuds.');
      return;
    }
    if (address != null) await connect();
  }

  Future<void> setDevice(BondedDevice d) async {
    await store!.setDevice(d.address, d.name);
    await client.disconnect();
    _log('device -> ${d.name} [${d.address}]');
    await _sync();
    await connect();
  }

  Future<void> connect() async {
    final addr = address;
    if (addr == null || conn == Conn.connecting) return;
    conn = Conn.connecting;
    error = null;
    _notify();
    try {
      await client.connect(addr);
      table = await client.readTouch();
      conn = Conn.connected;
      _notify();
      await _sync();
    } on BudsException catch (e) {
      await client.disconnect();
      _fail('${e.message}\n\nKeep the buds out of the case and connected. If HeyMelody is open, '
          'force-stop it — it holds the same control channel.');
    } on FormatException catch (e) {
      await client.disconnect();
      _fail('Unexpected reply from the buds: ${e.message}');
    }
  }

  Future<void> disconnect() async {
    await client.disconnect();
    if (conn != Conn.failed) conn = Conn.idle;
    _notify();
  }

  Future<String?> refresh() async {
    if (!client.connected) {
      await connect();
      return error;
    }
    try {
      table = await client.readTouch();
      _notify();
      await _sync();
      return null;
    } on BudsException catch (e) {
      return e.message;
    }
  }

  /// Returns an error message, or null on success.
  Future<String?> applySlot(Side side, Slot slot, BudAction action) async {
    final id = Preset.slotKey(side, slot);
    busySlots.add(id);
    _notify();
    try {
      final ok = await client.setTouch(side, slot, action);
      table = await client.readTouch();
      await _sync();
      _log('set ${side.label.toLowerCase()}.${slotTag(slot)} = ${BudActions.short(action.code)}${ok ? '' : ' (rejected)'}');
      return ok ? null : 'Buds rejected ${action.label} for ${side.label.toLowerCase()} ${slot.label.toLowerCase()}';
    } on BudsException catch (e) {
      return e.message;
    } finally {
      busySlots.remove(id);
      _notify();
    }
  }

  /// Returns a status message for the user.
  Future<String> applyPreset(Preset p) async {
    final t = table;
    if (t == null || !connected) return 'Not connected';
    final changes = p.diff(t);
    if (changes.isEmpty) return '${p.name} is already loaded';
    applyingPreset = p.name;
    _notify();
    var rejected = 0;
    try {
      for (final (side, slot, action) in changes) {
        if (!await client.setTouch(side, slot, action)) rejected++;
      }
      table = await client.readTouch();
      await _sync();
      _log('preset "${p.name}" loaded (${changes.length} change(s), $rejected rejected)');
      return rejected == 0 ? '${p.name} loaded' : '${p.name} loaded, $rejected change(s) rejected';
    } on BudsException catch (e) {
      return e.message;
    } finally {
      applyingPreset = null;
      _notify();
    }
  }

  // --- preset management -------------------------------------------------------

  /// Saves the current buds config as [name] with [shape]; a preset with the same name is
  /// overwritten in place.
  Future<void> saveCurrent(String name, PresetShape shape) async {
    final t = table;
    if (t == null) return;
    final p = Preset.fromTable(name, t, shape: shape);
    final i = presets.indexWhere((x) => x.name == name);
    final list = [...presets];
    if (i >= 0) {
      list[i] = p;
    } else {
      list.add(p);
    }
    await _setPresets(list);
  }

  Future<void> overwriteWithCurrent(Preset p) async {
    final t = table;
    if (t == null) return;
    await _setPresets([for (final x in presets) x == p ? Preset.fromTable(p.name, t, shape: p.shape) : x]);
  }

  Future<void> rename(Preset p, String name) async {
    if (presets.any((x) => x != p && x.name == name)) return;
    await _setPresets([for (final x in presets) x == p ? p.copyWith(name: name) : x]);
  }

  Future<void> setShape(Preset p, PresetShape shape) =>
      _setPresets([for (final x in presets) x == p ? p.copyWith(shape: shape) : x]);

  Future<void> move(Preset p, int delta) async {
    final list = [...presets];
    final i = list.indexOf(p);
    final j = i + delta;
    if (i < 0 || j < 0 || j >= list.length) return;
    list
      ..removeAt(i)
      ..insert(j, p);
    await _setPresets(list);
  }

  Future<void> delete(Preset p) => _setPresets(presets.where((x) => x != p).toList());

  Future<void> _setPresets(List<Preset> list) async {
    presets = list;
    _notify();
    await store!.savePresets(list);
    await _sync();
  }

  Future<void> _sync() => client.syncState(
        presetsJson: encodePresets(presets),
        address: address,
        deviceName: deviceName,
        active: activePreset?.name,
        hasActive: table != null,
      );

  // ---------------------------------------------------------------------------

  void _fail(String message) {
    conn = Conn.failed;
    error = message;
    _log('error: ${message.split('\n').first}');
    _notify();
  }

  void _log(String line) {
    final t = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    logLines.add('${two(t.hour)}:${two(t.minute)}:${two(t.second)}  $line');
    if (logLines.length > 400) logLines.removeRange(0, logLines.length - 400);
    _notify();
  }

  void clearLog() {
    logLines.clear();
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    client.disconnect();
    super.dispose();
  }
}
