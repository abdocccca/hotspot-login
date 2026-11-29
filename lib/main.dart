import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/services.dart';
import 'portal.dart';

const _net = MethodChannel('hotspot/net');
Future<void> bindWifi() async {
  try {
    await _net.invokeMethod('bindWifi');
  } catch (_) {}
}

void main() => runApp(const App());

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'دخول الهوت سبوت',
        locale: const Locale('ar'),
        builder: (c, w) => Directionality(textDirection: TextDirection.rtl, child: w!),
        theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.teal),
        home: const Home(),
      );
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  final _s = const FlutterSecureStorage();
  final _u = TextEditingController(), _p = TextEditingController(), _g = TextEditingController(text: '10.0.0.1');
  String msg = '';
  Status? st;
  bool busy = false, auto = true;
  Timer? _t;

  Portal get portal => Portal(base: 'http://${_g.text.trim()}');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _start();
  }

  // Light on battery and CPU: poll only while the app is on screen.
  void _start() {
    _t?.cancel();
    _t = Timer.periodic(const Duration(seconds: 45), (_) => _tick());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _start();
      _tick();
    } else {
      _t?.cancel();
      _t = null;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _t?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      _u.text = await _s.read(key: 'u') ?? '';
      _p.text = await _s.read(key: 'p') ?? '';
      _g.text = await _s.read(key: 'g') ?? '10.0.0.1';
      auto = (await _s.read(key: 'auto')) != '0';
    } catch (_) {}
    setState(() {});
    _tick();
  }

  Future<void> _save() async {
    try {
      await _s.write(key: 'u', value: _u.text.trim());
      await _s.write(key: 'p', value: _p.text);
      await _s.write(key: 'g', value: _g.text.trim());
      await _s.write(key: 'auto', value: auto ? '1' : '0');
    } catch (_) {}
  }

  Future<void> _tick() async {
    if (busy || !auto || _u.text.isEmpty) return;
    await bindWifi();
    if (await portal.online()) {
      await _refresh();
    } else {
      await _login();
    }
  }

  Future<void> _login() async {
    setState(() => busy = true);
    await bindWifi();
    await _save();
    final r = await portal.login(_u.text.trim(), _p.text);
    msg = r.message;
    if (r.ok) st = await portal.status();
    setState(() => busy = false);
  }

  Future<void> _refresh() async {
    final s = await portal.status();
    if (mounted) setState(() => st = s);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('دخول الهوت سبوت')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          TextField(controller: _u, decoration: const InputDecoration(labelText: 'رقم الكرت / اسم المستخدم')),
          TextField(controller: _p, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور (سيبها فاضية لو الكرت رقم بس)')),
          TextField(controller: _g, decoration: const InputDecoration(labelText: 'عنوان الراوتر')),
          SwitchListTile(title: const Text('دخول تلقائي'), value: auto, onChanged: (v) => setState(() => auto = v)),
          Row(children: [
            Expanded(child: FilledButton(onPressed: busy ? null : _login, child: const Text('دخول'))),
            const SizedBox(width: 8),
            OutlinedButton(onPressed: busy ? null : () async { await portal.logout(); setState(() { st = null; msg = 'تم الخروج'; }); }, child: const Text('خروج')),
            const SizedBox(width: 8),
            OutlinedButton(onPressed: _refresh, child: const Text('تحديث')),
          ]),
          if (busy) const LinearProgressIndicator(),
          if (msg.isNotEmpty) Padding(padding: const EdgeInsets.all(8), child: Text(msg)),
          if (st != null) ...st!.fields.entries.map((e) => ListTile(dense: true, title: Text(e.key), trailing: Text(e.value))),
        ]),
      );
}
