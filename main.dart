import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_wireguard_tunnel/flutter_wireguard_tunnel.dart';

void main() => runApp(const AriyanApp());

const Color bg = Color(0xFF020705);
const Color panel = Color(0xFF07140F);
const Color panel2 = Color(0xFF0B1D15);
const Color neon = Color(0xFF00F59B);
const Color neon2 = Color(0xFF00B978);
const Color gold = Color(0xFFFFD45E);
const Color muted = Color(0xFF91A99D);

class Server {
  final String id, name, flag, region;
  const Server(this.id, this.name, this.flag, this.region);
}
const servers = [
  Server('bd', 'Bangladesh', '🇧🇩', 'Asia'),
  Server('sg', 'Singapore', '🇸🇬', 'Asia'),
  Server('in', 'India', '🇮🇳', 'Asia'),
  Server('jp', 'Japan', '🇯🇵', 'Asia'),
  Server('de', 'Germany', '🇩🇪', 'Europe'),
  Server('us', 'USA', '🇺🇸', 'America'),
];

class AriyanApp extends StatelessWidget {
  const AriyanApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'ARiYAN VPN',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: bg,
      colorScheme: const ColorScheme.dark(primary: neon, surface: panel),
      useMaterial3: true,
      fontFamily: 'Roboto',
    ),
    home: const AriyanHome(),
  );
}

class AriyanHome extends StatefulWidget {
  const AriyanHome({super.key});
  @override
  State<AriyanHome> createState() => _AriyanHomeState();
}

class _AriyanHomeState extends State<AriyanHome> with TickerProviderStateMixin {
  final WireGuardTunnel tunnel = const WireGuardTunnel();
  final Map<String, String> configs = {};
  int tab = 0;
  int selected = 0;
  String status = 'Disconnected';
  String? error;
  bool busy = false;
  bool autoConnect = false;
  bool dnsProtection = true;
  String period = 'Today';
  Timer? statusTimer;

  @override
  void initState() {
    super.initState();
    _load();
    statusTimer = Timer.periodic(const Duration(seconds: 2), (_) => _refreshState());
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      for (final s in servers) {
        final value = prefs.getString('config_${s.id}');
        if (value != null && value.trim().isNotEmpty) configs[s.id] = value;
      }
      autoConnect = prefs.getBool('auto_connect') ?? false;
      dnsProtection = prefs.getBool('dns_protection') ?? true;
    });
    await _refreshState();
  }

  Future<void> _refreshState() async {
    try {
      final state = await tunnel.state();
      if (!mounted) return;
      setState(() {
        if (state == WireGuardState.up) {
          status = 'Connected';
        } else if (!busy) {
          status = 'Disconnected';
        }
      });
    } catch (_) {
      // A missing platform VPN service is shown as disconnected, never as connected.
    }
  }

  Future<void> _connect() async {
    final server = servers[selected];
    final text = configs[server.id];
    if (text == null || text.trim().isEmpty) {
      _editConfig(server);
      return;
    }
    setState(() { busy = true; error = null; status = 'Connecting'; });
    try {
      final config = WireGuardConfig.parse(text);
      final permitted = await tunnel.prepare();
      if (!permitted) throw Exception('VPN permission was not granted.');
      await tunnel.start(config);
      final actual = await tunnel.state();
      if (actual != WireGuardState.up) throw Exception('Tunnel did not reach the UP state.');
      if (!mounted) return;
      setState(() {
        status = 'Connected';
        busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        status = 'Disconnected';
        busy = false;
        error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _disconnect() async {
    setState(() { busy = true; status = 'Disconnecting'; });
    try {
      await tunnel.stop();
    } catch (e) {
      error = e.toString();
    }
    if (!mounted) return;
    setState(() {
      busy = false;
      status = 'Disconnected';
    });
  }

  Future<void> _editConfig(Server server) async {
    final controller = TextEditingController(text: configs[server.id] ?? '');
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: panel2,
        title: Text('${server.flag} ${server.name} configuration'),
        content: SizedBox(
          width: 520,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Paste a WireGuard client config for this country. For this app, remove the [Interface] PrivateKey line so the device-generated key stays on this phone. The server must already have this device public key registered as a peer.', style: TextStyle(color: muted, fontSize: 12)),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              minLines: 8,
              maxLines: 12,
              style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
              decoration: const InputDecoration(hintText: '[Interface]\\nAddress = 10.8.0.2/32\\nDNS = 1.1.1.1\\n\\n[Peer]\\nPublicKey = ...\\nEndpoint = host:51820\\nAllowedIPs = 0.0.0.0/0, ::/0', border: OutlineInputBorder()),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('CANCEL')),
          FilledButton(onPressed: () => Navigator.pop(ctx, controller.text), child: const Text('SAVE CONFIG')),
        ],
      ),
    );
    if (result == null) return;
    try {
      WireGuardConfig.parse(result);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('config_${server.id}', result);
      if (!mounted) return;
      setState(() { configs[server.id] = result; error = null; });
      _snack('Configuration saved. Server peer must be registered before connecting.');
    } catch (e) {
      _snack('Invalid WireGuard config: $e');
    }
  }


  Future<void> _showDevicePublicKey() async {
    try {
      final key = await tunnel.publicKey();
      if (!mounted) return;
      showDialog(context: context, builder: (ctx) => AlertDialog(
        backgroundColor: panel2,
        title: const Text('Device Public Key'),
        content: SelectableText(key, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
        actions: [
          TextButton(onPressed: () async {
            await Clipboard.setData(ClipboardData(text: key));
            if (ctx.mounted) Navigator.pop(ctx);
            _snack('Public key copied. Add it as a peer on your WireGuard server.');
          }, child: const Text('COPY')),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('CLOSE')),
        ],
      ));
    } catch (e) {
      _snack('Could not generate device key: $e');
    }
  }

  Future<void> _toggleSetting(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
    if (!mounted) return;
    setState(() {
      if (key == 'auto_connect') autoConnect = value;
      if (key == 'dns_protection') dnsProtection = value;
    });
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: panel2));
  }

  @override
  void dispose() {
    statusTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _home(),
      _serverPage(),
      _statsPage(),
      _settingsPage(),
    ];
    return Scaffold(
      body: SafeArea(child: IndexedStack(index: tab, children: pages)),
      bottomNavigationBar: _bottomNav(),
    );
  }

  Widget _bottomNav() => Container(
    decoration: const BoxDecoration(color: Color(0xFF030A06), border: Border(top: BorderSide(color: Color(0x5530E99B)))),
    child: NavigationBar(
      height: 67, backgroundColor: const Color(0xFF030A06), indicatorColor: const Color(0x3322E995),
      selectedIndex: tab, onDestinationSelected: (v) => setState(() => tab = v),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home, color: neon), label: 'Home'),
        NavigationDestination(icon: Icon(Icons.dns_outlined), selectedIcon: Icon(Icons.dns, color: neon), label: 'Servers'),
        NavigationDestination(icon: Icon(Icons.bar_chart), selectedIcon: Icon(Icons.bar_chart, color: neon), label: 'Stats'),
        NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings, color: neon), label: 'Settings'),
      ],
    ),
  );

  Widget _home() {
    final s = servers[selected];
    final up = status == 'Connected';
    return ListView(padding: const EdgeInsets.fromLTRB(17, 10, 17, 20), children: [
      Row(children: [
        const CrownShield(size: 55),
        const SizedBox(width: 9),
        const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('ARiYAN VPN', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic, letterSpacing: 1.0)),
          Text('Secure • Fast • Unlimited', style: TextStyle(color: Colors.white70, fontSize: 11)),
        ])),
        const Icon(Icons.wifi, color: Colors.white70),
        const SizedBox(width: 5),
        const Icon(Icons.battery_full, color: Colors.white70),
      ]),
      const SizedBox(height: 16),
      Container(
        height: 270,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(25),
          border: Border.all(color: neon.withOpacity(.42)),
          gradient: const RadialGradient(center: Alignment(0, .1), radius: 1.0, colors: [Color(0xFF075B3C), Color(0xFF092116), bg]),
          boxShadow: [BoxShadow(color: neon.withOpacity(.12), blurRadius: 25)],
        ),
        child: Stack(alignment: Alignment.center, children: [
          const Positioned.fill(child: CustomPaint(painter: GlobePainter())),
          Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Spacer(),
            const CrownShield(size: 0),
            const SizedBox(height: 7),
            GestureDetector(
              onTap: busy ? null : (up ? _disconnect : _connect),
              child: Container(
                width: 158, height: 158,
                decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFF03110B), border: Border.all(color: neon, width: 3), boxShadow: [BoxShadow(color: neon.withOpacity(.35), blurRadius: 27, spreadRadius: 3), const BoxShadow(color: Color(0xFF001C10), blurRadius: 10)]),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(up ? Icons.lock : Icons.power_settings_new, color: neon, size: 61),
                  const SizedBox(height: 4),
                  Text(busy ? status.toUpperCase() : up ? 'TAP TO DISCONNECT' : 'TAP TO CONNECT', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                ]),
              ),
            ),
            const Spacer(),
          ]),
        ]),
      ),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(child: _metric(Icons.download, 'Download', '—', 'Measured after connection')),
        const SizedBox(width: 10),
        Expanded(child: _metric(Icons.upload, 'Upload', '—', 'Measured after connection')),
      ]),
      const SizedBox(height: 10),
      InkWell(
        onTap: () => setState(() => tab = 1),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: _card(),
          child: Row(children: [
            const Icon(Icons.location_on, color: neon, size: 25),
            const SizedBox(width: 9),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(up ? 'VPN LOCATION' : 'SELECTED SERVER', style: const TextStyle(color: muted, fontSize: 9, letterSpacing: 1.2)),
              Text('${s.flag} ${s.name}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
            ])),
            Text(configs.containsKey(s.id) ? 'CONFIGURED' : 'SETUP', style: TextStyle(color: configs.containsKey(s.id) ? neon : gold, fontSize: 9, fontWeight: FontWeight.bold)),
            const Icon(Icons.chevron_right, color: neon),
          ]),
        ),
      ),
      const SizedBox(height: 9),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: _card(),
        child: Row(children: [
          const Icon(Icons.public, color: neon),
          const SizedBox(width: 9),
          const Expanded(child: Text('Your public IP', style: TextStyle(color: muted, fontSize: 11))),
          Text(up ? 'Tunnel active' : 'Not connected', style: TextStyle(color: up ? neon : muted, fontWeight: FontWeight.bold, fontSize: 11)),
        ]),
      ),
      if (error != null) ...[
        const SizedBox(height: 10),
        Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(0xFF351313), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.redAccent.withOpacity(.5))), child: Text(error!, style: const TextStyle(color: Colors.redAccent, fontSize: 11))),
      ],
      const SizedBox(height: 10),
      Center(child: Text(status == 'Connected' ? 'WireGuard tunnel is active' : 'Free to use • No ads • No subscription', style: const TextStyle(color: muted, fontSize: 10))),
    ]);
  }

  Widget _metric(IconData icon, String title, String value, String sub) => Container(
    padding: const EdgeInsets.all(13), decoration: _card(),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [Icon(icon, color: neon, size: 19), const SizedBox(width: 6), Text(title, style: const TextStyle(color: muted, fontSize: 11))]),
      const SizedBox(height: 8),
      Text(value, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w900)),
      Text(sub, style: const TextStyle(color: muted, fontSize: 9)),
    ]),
  );

  Widget _serverPage() => _ServerList(
    selected: selected,
    configs: configs,
    onSelect: (i) => setState(() { selected = i; tab = 0; }),
    onConfig: (s) => _editConfig(s),
  );

  Widget _statsPage() => ListView(padding: const EdgeInsets.all(18), children: [
    const Text('Network Stats', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w900)),
    const SizedBox(height: 5),
    const Text('Live usage is available from the tunnel telemetry integration.', style: TextStyle(color: muted, fontSize: 11)),
    const SizedBox(height: 18),
    Row(children: ['Today', 'This Week', 'This Month'].map((p) => Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: ChoiceChip(label: Text(p, style: const TextStyle(fontSize: 10)), selected: period == p, onSelected: (_) => setState(() => period = p), selectedColor: neon2)))).toList()),
    const SizedBox(height: 15),
    _metric(Icons.download, 'Download total', '—', 'No traffic data yet'),
    const SizedBox(height: 10),
    _metric(Icons.upload, 'Upload total', '—', 'No traffic data yet'),
    const SizedBox(height: 10),
    _metric(Icons.speed, 'Average speed', '—', 'Not measured'),
    const SizedBox(height: 18),
    Container(height: 155, decoration: _card(), child: const Center(child: Text('Traffic graph appears when real telemetry is connected.', textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 11)))),
  ]);

  Widget _settingsPage() => ListView(padding: const EdgeInsets.all(18), children: [
    const Text('Settings', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w900)),
    const SizedBox(height: 15),
    Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), gradient: const LinearGradient(colors: [Color(0xFF124C34), Color(0xFF07130D)]), border: Border.all(color: neon.withOpacity(.4))), child: Row(children: [
      const CrownShield(size: 48),
      const SizedBox(width: 12),
      const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('ARiYAN VPN', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)), Text('Free for everyone', style: TextStyle(color: neon, fontSize: 11))])),
      const Text('v1.0.0', style: TextStyle(color: neon, fontWeight: FontWeight.bold)),
    ])),
    const SizedBox(height: 14),
    _switchTile(Icons.autorenew, 'Auto Connect', 'Connection automation needs saved server config', autoConnect, (v) => _toggleSetting('auto_connect', v)),
    _switchTile(Icons.shield, 'DNS Protection', 'Uses DNS from the selected WireGuard profile', dnsProtection, (v) => _toggleSetting('dns_protection', v)),
    InkWell(
      onTap: _showDevicePublicKey,
      borderRadius: BorderRadius.circular(16),
      child: _settingTile(Icons.key, 'Device Public Key', 'Show and copy this phone\'s WireGuard public key for server registration'),
    ),
    _settingTile(Icons.security, 'Kill Switch', 'Use Android Settings → VPN → Always-on VPN. Block connections without VPN there.'),
    _settingTile(Icons.language, 'Language', 'English (Bengali can be added)'),
    _settingTile(Icons.palette, 'Theme', 'Dark Emerald VIP'),
    _settingTile(Icons.info_outline, 'About App', 'ARiYAN VPN • WireGuard client'),
    _settingTile(Icons.privacy_tip_outlined, 'Privacy Policy', 'Publish a real policy before public distribution'),
    const SizedBox(height: 8),
    const Text('Important: the switches above do not claim system-level kill-switch enforcement. Use Android system Always-on VPN settings for that protection.', style: TextStyle(color: muted, fontSize: 10)),
  ]);

  Widget _switchTile(IconData icon, String title, String sub, bool value, ValueChanged<bool> onChanged) => Container(
    margin: const EdgeInsets.only(bottom: 9), decoration: _card(),
    child: SwitchListTile(value: value, onChanged: onChanged, activeColor: neon, secondary: Icon(icon, color: neon), title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)), subtitle: Text(sub, style: const TextStyle(color: muted, fontSize: 9))),
  );
  Widget _settingTile(IconData icon, String title, String sub) => Container(
    margin: const EdgeInsets.only(bottom: 9), padding: const EdgeInsets.all(14), decoration: _card(),
    child: Row(children: [Icon(icon, color: neon), const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)), Text(sub, style: const TextStyle(color: muted, fontSize: 9))])), const Icon(Icons.chevron_right, color: muted)]),
  );
}

class _ServerList extends StatefulWidget {
  final int selected;
  final Map<String,String> configs;
  final ValueChanged<int> onSelect;
  final ValueChanged<Server> onConfig;
  const _ServerList({required this.selected, required this.configs, required this.onSelect, required this.onConfig});
  @override
  State<_ServerList> createState() => _ServerListState();
}
class _ServerListState extends State<_ServerList> {
  String filter = 'All';
  String query = '';
  @override
  Widget build(BuildContext context) {
    final visible = servers.asMap().entries.where((e) {
      final s = e.value;
      return (filter == 'All' || s.region == filter) && s.name.toLowerCase().contains(query.toLowerCase());
    }).toList();
    return ListView(padding: const EdgeInsets.all(17), children: [
      Row(children: [const Icon(Icons.arrow_back, color: Colors.white70), const SizedBox(width: 12), const Text('Server Selection', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900))]),
      const SizedBox(height: 16),
      TextField(onChanged: (v) => setState(() => query = v), decoration: InputDecoration(prefixIcon: const Icon(Icons.search, color: muted), hintText: 'Search Country...', filled: true, fillColor: panel2, border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none))),
      const SizedBox(height: 12),
      Row(children: ['All','Asia','Europe','America'].map((v) => Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: ChoiceChip(label: Text(v, style: const TextStyle(fontSize: 10)), selected: filter == v, onSelected: (_) => setState(() => filter = v), selectedColor: neon2)))).toList()),
      const SizedBox(height: 12),
      ...visible.map((entry) {
        final i = entry.key; final s = entry.value; final chosen = i == widget.selected; final ready = widget.configs.containsKey(s.id);
        return Container(
          margin: const EdgeInsets.only(bottom: 9),
          decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(17), border: Border.all(color: chosen ? neon : const Color(0xFF173629), width: chosen ? 1.7 : 1), boxShadow: chosen ? [BoxShadow(color: neon.withOpacity(.14), blurRadius: 14)] : []),
          child: ListTile(
            onTap: () => widget.onSelect(i),
            leading: Text(s.flag, style: const TextStyle(fontSize: 29)),
            title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
            subtitle: Text(ready ? 'Configuration saved' : 'Not configured yet', style: TextStyle(color: ready ? neon : gold, fontSize: 10)),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.signal_cellular_alt, color: ready ? neon : muted, size: 19),
              const SizedBox(width: 7),
              IconButton(onPressed: () => widget.onConfig(s), icon: const Icon(Icons.tune, color: neon, size: 19), tooltip: 'Configure server'),
              Icon(chosen ? Icons.check_circle : Icons.chevron_right, color: chosen ? neon : Colors.white70),
            ]),
          ),
        );
      }),
      Container(padding: const EdgeInsets.all(13), decoration: _serverCard(), child: const Row(children: [Icon(Icons.bolt, color: gold, size: 27), SizedBox(width: 9), Expanded(child: Text('Fastest Server', style: TextStyle(fontWeight: FontWeight.bold))), Text('Requires measured ping', style: TextStyle(color: muted, fontSize: 9))])),
      const SizedBox(height: 10),
      const Text('Country entries are placeholders until a real WireGuard server configuration is installed. Ping bars are not live measurements.', style: TextStyle(color: muted, fontSize: 10)),
    ]);
  }
}
BoxDecoration _serverCard() => BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(17), border: Border.all(color: neon.withOpacity(.25)));
BoxDecoration _card() => BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFF17402D)));

class CrownShield extends StatelessWidget {
  final double size;
  const CrownShield({super.key, required this.size});
  @override
  Widget build(BuildContext context) {
    if (size == 0) return const SizedBox(height: 0);
    return SizedBox(width: size, height: size, child: Stack(alignment: Alignment.center, children: [
      Icon(Icons.shield, size: size, color: neon, shadows: [Shadow(color: neon.withOpacity(.8), blurRadius: 14)]),
      Positioned(top: 0, child: Icon(Icons.workspace_premium, size: size*.42, color: gold)),
      Text('A', style: TextStyle(fontSize: size*.42, fontWeight: FontWeight.w900, color: neon, shadows: [Shadow(color: neon.withOpacity(.9), blurRadius: 10)])),
    ]));
  }
}

class GlobePainter extends CustomPainter {
  const GlobePainter();
  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width/2, size.height*.55);
    final r = size.width*.43;
    final p = Paint()..style = PaintingStyle.stroke..strokeWidth = 0.8..color = neon.withOpacity(.28);
    canvas.drawCircle(c, r, p);
    canvas.drawOval(Rect.fromCenter(center:c, width:r*1.25, height:r*2), p);
    canvas.drawOval(Rect.fromCenter(center:c, width:r*1.7, height:r*2), p);
    for (int i=-2;i<=2;i++) {
      final y = c.dy + i*r*.32;
      final w = r * (1.0 - (i.abs()*.12));
      canvas.drawOval(Rect.fromCenter(center:Offset(c.dx,y), width:w*2, height:r*.24), p);
    }
    final glow = Paint()..color = neon.withOpacity(.15)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22);
    canvas.drawCircle(c, r*.9, glow);
    final path = Path();
    path.moveTo(c.dx-r*1.5, c.dy+r*.65);
    path.quadraticBezierTo(c.dx, c.dy+r*1.05, c.dx+r*1.5, c.dy+r*.65);
    canvas.drawPath(path, Paint()..color=neon.withOpacity(.7)..style=PaintingStyle.stroke..strokeWidth=1.5);
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
