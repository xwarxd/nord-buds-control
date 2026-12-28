// Renders each tab at phone size with realistic data and fails on any layout/build error.
import 'dart:typed_data';

import 'package:budctl/controller.dart';
import 'package:budctl/presets.dart';
import 'package:budctl/protocol.dart';
import 'package:budctl/screens/controls_screen.dart';
import 'package:budctl/screens/presets_screen.dart';
import 'package:budctl/screens/system_screen.dart';
import 'package:budctl/shapes.dart';
import 'package:budctl/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

TouchTable table() {
  const entries = [
    '01 01 01 00', '01 01 02 01', '01 01 03 05', '01 01 04 08', '01 01 05 07',
    '02 01 01 00', '02 01 02 03', '02 01 03 06', '02 01 04 08', '02 02 05 00', '02 03 05 00',
  ];
  final bytes = '00 0b ${entries.join(' ')}'.split(' ').map((x) => int.parse(x, radix: 16)).toList();
  return TouchTable.parse(Uint8List.fromList(bytes));
}

BudsController fake(int presetCount) {
  final c = BudsController()
    ..conn = Conn.connected
    ..table = table();
  final names = ['Music', 'Calls & meetings', 'Gym', 'Gaming mode extra long name', 'Sleep'];
  c.presets = [
    for (var i = 0; i < presetCount; i++)
      Preset.fromTable(names[i], c.table!, shape: PresetShape.values[i])
  ];
  c.logLines.addAll(['12:00:01  link up', '12:00:01  tx aa 0a 00 00 08 01 01 03 00 02 03 01']);
  return c;
}

Future<void> pumpScreen(WidgetTester tester, Widget screen) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.75; // ~393 x 851 dp
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: Scaffold(body: SafeArea(child: screen))));
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  for (final n in [0, 2, 5]) {
    testWidgets('presets tab renders with $n presets', (tester) async {
      await pumpScreen(tester, PresetsScreen(c: fake(n), onOpenControls: () {}, onPickDevice: () {}));
      expect(tester.takeException(), isNull);
      if (n > 0) expect(find.text('Music'), findsOneWidget);
    });
  }

  testWidgets('controls tab renders both sides', (tester) async {
    await pumpScreen(tester, ControlsScreen(c: fake(2), onPickDevice: () {}));
    expect(tester.takeException(), isNull);
    expect(find.text('▸ play/pause'), findsOneWidget); // left double tap
    await tester.tap(find.text('RIGHT BUD  ▶'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('▸ assistant'), findsOneWidget); // right double tap
    expect(tester.takeException(), isNull);
  });

  testWidgets('system tab renders', (tester) async {
    await pumpScreen(tester, SystemScreen(c: fake(3), onPickDevice: () {}));
    expect(tester.takeException(), isNull);
    expect(find.text('// quick settings'), findsOneWidget);
  });

  testWidgets('error state renders', (tester) async {
    final c = fake(1)
      ..conn = Conn.failed
      ..error = 'read failed, socket might closed or timeout\n\nKeep the buds out of the case.';
    await pumpScreen(tester, PresetsScreen(c: c, onOpenControls: () {}, onPickDevice: () {}));
    expect(tester.takeException(), isNull);
  });

  testWidgets('save dialog shows the shape picker and returns name + shape', (tester) async {
    final c = fake(2); // circle + square taken
    late Future<(String, PresetShape)?> result;
    await pumpScreen(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => result = promptSave(context, c),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
    expect(find.text('save as preset'), findsOneWidget);
    expect(find.byType(ShapeIcon), findsNWidgets(PresetShape.values.length));
    await tester.enterText(find.byType(TextField), 'Night');
    await tester.pump();
    await tester.tap(find.text('SAVE'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(await result, ('Night', PresetShape.triangle)); // first free shape
  });

  testWidgets('system tab shows the single tile preview with the active shape', (tester) async {
    final c = fake(3); // all three share the table, so "Music" (circle) is active
    await pumpScreen(tester, SystemScreen(c: c, onPickDevice: () {}));
    expect(tester.takeException(), isNull);
    expect(find.text('Next: Calls & meetings'), findsOneWidget);
  });
}
