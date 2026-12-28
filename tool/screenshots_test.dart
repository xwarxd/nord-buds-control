// Draws the app's screens with sample data and saves them as pictures for the README.
// Run: flutter test tool/screenshots_test.dart --update-goldens
import 'dart:io';

import 'package:budctl/screens/controls_screen.dart';
import 'package:budctl/screens/presets_screen.dart';
import 'package:budctl/screens/system_screen.dart';
import 'package:budctl/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test/screens_smoke_test.dart' show fake;

Future<void> _font(String family, String path) async {
  final loader = FontLoader(family)
    ..addFont(Future.value(ByteData.sublistView(File(path).readAsBytesSync())));
  await loader.load();
}

void main() {
  setUpAll(() async {
    final root = Platform.environment['FLUTTER_ROOT'];
    await _font('monospace', 'C:/Windows/Fonts/consola.ttf');
    if (root != null) {
      await _font('MaterialIcons', '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    }
  });

  Future<void> shot(WidgetTester tester, String name, Widget screen) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: Scaffold(body: SafeArea(child: screen)),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('../docs/images/$name.png'));
  }

  testWidgets('presets', (t) => shot(t, 'presets', PresetsScreen(c: fake(4), onOpenControls: () {}, onPickDevice: () {})));
  testWidgets('controls', (t) => shot(t, 'controls', ControlsScreen(c: fake(2), onPickDevice: () {})));
  testWidgets('system', (t) => shot(t, 'system', SystemScreen(c: fake(3), onPickDevice: () {})));
}
