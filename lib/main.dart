import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'buds.dart';
import 'controller.dart';
import 'screens/controls_screen.dart';
import 'screens/presets_screen.dart';
import 'screens/system_screen.dart';
import 'theme.dart';
import 'widgets.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Term.surface,
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  runApp(const BudsApp());
}

class BudsApp extends StatelessWidget {
  const BudsApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Buds Control',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: const Shell(),
      );
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  final c = BudsController();
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _boot();
  }

  Future<void> _boot() async {
    await c.start();
    if (mounted && c.address == null && c.conn != Conn.failed) await _pickDevice(auto: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    c.dispose();
    super.dispose();
  }

  // Release the control channel in the background so HeyMelody / the tiles can use it.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      c.disconnect();
    } else if (state == AppLifecycleState.resumed &&
        c.store != null &&
        c.address != null &&
        !c.connected &&
        c.conn != Conn.connecting) {
      c.connect();
    }
  }

  Future<void> _pickDevice({bool auto = false}) async {
    List<BondedDevice> devices;
    try {
      devices = await c.client.bondedDevices();
    } on BudsException catch (e) {
      if (mounted) snack(context, e.message);
      return;
    }
    final likely = devices.where((d) => RegExp('buds|oneplus|nord', caseSensitive: false).hasMatch(d.name)).toList();
    if (auto && likely.length == 1) {
      await c.setDevice(likely.first);
      return;
    }
    if (!mounted) return;
    final chosen = await showModalBottomSheet<BondedDevice>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
          child: ListView(
            shrinkWrap: true,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 4),
                child: Text('// select earbuds',
                    style: TextStyle(color: Term.cyan, fontWeight: FontWeight.w700, fontSize: 15)),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text('paired devices', style: TextStyle(color: Term.dim, fontSize: 11)),
              ),
              if (devices.isEmpty)
                const ListTile(title: Text('No paired devices. Pair the buds in Bluetooth settings first.')),
              for (final d in [...likely, ...devices.where((d) => !likely.contains(d))])
                ListTile(
                  leading: Icon(likely.contains(d) ? Icons.headphones : Icons.bluetooth,
                      color: likely.contains(d) ? Term.cyan : Term.dim),
                  title: Text(d.name),
                  subtitle: Text(d.address, style: const TextStyle(color: Term.dim, fontSize: 11)),
                  trailing: d.address == c.address ? const Icon(Icons.check, color: Term.green) : null,
                  onTap: () => Navigator.pop(ctx, d),
                ),
            ],
          ),
        ),
      ),
    );
    if (chosen != null) await c.setDevice(chosen);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) => Scaffold(
        body: SafeArea(
          bottom: false,
          child: IndexedStack(
            index: _tab,
            children: [
              PresetsScreen(
                c: c,
                onOpenControls: () => setState(() => _tab = 1),
                onPickDevice: _pickDevice,
              ),
              ControlsScreen(c: c, onPickDevice: _pickDevice),
              SystemScreen(c: c, onPickDevice: _pickDevice),
            ],
          ),
        ),
        bottomNavigationBar: DecoratedBox(
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: Term.line))),
          child: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: const [
              NavigationDestination(
                  icon: Icon(Icons.grid_view_outlined), selectedIcon: Icon(Icons.grid_view_rounded), label: 'PRESETS'),
              NavigationDestination(icon: Icon(Icons.tune_outlined), selectedIcon: Icon(Icons.tune), label: 'CONTROLS'),
              NavigationDestination(icon: Icon(Icons.terminal_outlined), selectedIcon: Icon(Icons.terminal), label: 'SYSTEM'),
            ],
          ),
        ),
      ),
    );
  }
}
