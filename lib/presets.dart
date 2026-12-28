import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'protocol.dart';
import 'shapes.dart';

/// Short terminal-style slot names.
String slotTag(Slot slot) => switch (slot.id) {
      'single' => 'tap_x1',
      'double' => 'tap_x2',
      'triple' => 'tap_x3',
      'slide' => 'slide',
      'hold' => 'hold',
      _ => slot.id,
    };

Iterable<Slot> get editableSlots => slots.where((s) => s.editable);

/// The first shape no other preset uses (wraps around after all 8 are taken).
PresetShape nextFreeShape(Iterable<Preset> existing) {
  final used = {for (final p in existing) p.shape};
  return PresetShape.values.firstWhere((s) => !used.contains(s),
      orElse: () => PresetShape.values[existing.length % PresetShape.values.length]);
}

/// A saved set of gesture actions. values: "side:type" -> action code.
class Preset {
  final String name;
  final Map<String, int> values;
  final PresetShape shape;
  const Preset(this.name, this.values, {this.shape = PresetShape.circle});

  static String slotKey(Side side, Slot slot) => '${side.code}:${slot.type}';

  factory Preset.fromTable(String name, TouchTable table, {PresetShape shape = PresetShape.circle}) {
    final values = <String, int>{};
    for (final side in Side.values) {
      for (final slot in editableSlots) {
        final v = table.value(side, slot);
        if (v != null) values[slotKey(side, slot)] = v;
      }
    }
    return Preset(name, values, shape: shape);
  }

  Preset copyWith({String? name, Map<String, int>? values, PresetShape? shape}) =>
      Preset(name ?? this.name, values ?? this.values, shape: shape ?? this.shape);

  /// The changes needed to go from [table] to this preset.
  List<(Side, Slot, BudAction)> diff(TouchTable table) {
    final out = <(Side, Slot, BudAction)>[];
    for (final side in Side.values) {
      for (final slot in editableSlots) {
        final want = values[slotKey(side, slot)];
        if (want == null) continue;
        if (BudActions.same(table.value(side, slot), want)) continue;
        final action = slot.options.where((a) => BudActions.same(a.code, want)).firstOrNull;
        if (action != null) out.add((side, slot, action));
      }
    }
    return out;
  }

  /// Non-off gestures as (side letter, slot tag, action) for display.
  List<(String, String, String)> mappings() => [
        for (final side in Side.values)
          for (final slot in editableSlots)
            if ((values[slotKey(side, slot)] ?? 0) != 0)
              (side.label[0], slotTag(slot), BudActions.short(values[slotKey(side, slot)])),
      ];

  Map<String, Object> toJson() => {'name': name, 'icon': shape.name, 'values': values};

  factory Preset.fromJson(Map<String, dynamic> j, {PresetShape fallback = PresetShape.circle}) => Preset(
        j['name'] as String,
        (j['values'] as Map<String, dynamic>).map((k, v) => MapEntry(k, v as int)),
        shape: PresetShape.byName(j['icon'] as String?) ?? fallback,
      );
}

/// Decodes stored presets; ones saved before shapes existed get the next free shape.
List<Preset> decodePresets(String raw) {
  final out = <Preset>[];
  for (final j in (jsonDecode(raw) as List<dynamic>).cast<Map<String, dynamic>>()) {
    out.add(Preset.fromJson(j, fallback: nextFreeShape(out)));
  }
  return out;
}

String encodePresets(List<Preset> list) => jsonEncode([for (final p in list) p.toJson()]);

class Store {
  final SharedPreferences prefs;
  Store(this.prefs);

  static Future<Store> open() async => Store(await SharedPreferences.getInstance());

  String? get address => prefs.getString('address');
  String? get deviceName => prefs.getString('deviceName');
  Future<void> setDevice(String address, String name) async {
    await prefs.setString('address', address);
    await prefs.setString('deviceName', name);
  }

  List<Preset> get presets {
    final raw = prefs.getString('presets');
    if (raw == null) return [];
    try {
      return decodePresets(raw);
    } catch (_) {
      return [];
    }
  }

  Future<void> savePresets(List<Preset> list) => prefs.setString('presets', encodePresets(list));
}
