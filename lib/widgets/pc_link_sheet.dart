import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../core/theme/app_theme.dart';
import '../player/player_controller.dart';
import '../screens/remote_screen.dart';
import '../services/pc_link.dart';
import '../services/pc_link_manager.dart';
import '../services/youtube_source.dart';

/// PC: "Hubungkan HP" (QR + kode). HP: "Sambungkan ke PC".
Future<void> showPcLinkSheet(BuildContext context, PlayerController c) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: const Color(0xFF181818),
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: YoutubeSource.isWindows ? const _PcPanel() : _PhonePanel(controller: c),
    ),
  );
}

const _title = TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold);
const _muted = TextStyle(color: Colors.white60, fontSize: 13, height: 1.4);

// ---------------------------------------------------------------- PC

class _PcPanel extends StatefulWidget {
  const _PcPanel();

  @override
  State<_PcPanel> createState() => _PcPanelState();
}

class _PcPanelState extends State<_PcPanel> {
  final _link = PcLinkManager.instance;
  List<String> _addresses = const [];
  int _selected = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadAddresses();
  }

  Future<void> _loadAddresses() async {
    final list = await localIpv4Addresses();
    if (mounted) setState(() => _addresses = list);
  }

  Future<void> _toggle(bool on) async {
    setState(() => _busy = true);
    try {
      await _link.setServer(on);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Gagal menyalakan: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: _link.serverOn,
      builder: (context, on, _) => ValueListenableBuilder<String>(
        valueListenable: _link.pairCode,
        builder: (context, code, _) {
          final ip = _addresses.isEmpty ? null : _addresses[_selected.clamp(0, _addresses.length - 1)];
          final url = ip == null ? null : 'http://$ip:${_link.port}/hubungkan?k=$code';
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Hubungkan HP', style: _title),
                const SizedBox(height: 6),
                const Text(
                    'Sinkronkan lagu disukai, playlist, dan riwayat dengan ArchiveMusic di HP, '
                    'dan atur lagu di PC dari HP. Lewat Wi-Fi yang sama, tanpa internet.',
                    style: _muted),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: on,
                  onChanged: _busy ? null : _toggle,
                  title: const Text('Izinkan HP tersambung', style: TextStyle(color: Colors.white)),
                ),
                if (on) ...[
                  if (url == null)
                    const Text('PC ini tidak tersambung ke Wi-Fi/jaringan lokal.',
                        style: TextStyle(color: Colors.orangeAccent))
                  else
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                            color: Colors.white, borderRadius: BorderRadius.circular(12)),
                        child: QrImageView(data: url, size: 200, backgroundColor: Colors.white),
                      ),
                    ),
                  const SizedBox(height: 16),
                  const Text(
                      '1. Pindai QR ini dengan kamera HP.\n'
                      '2. Ketuk "Buka di ArchiveMusic" di halaman yang terbuka.',
                      style: _muted),
                  const SizedBox(height: 12),
                  if (ip != null)
                    SelectableText(
                        'Atau ketik manual di HP:\nAlamat  $ip:${_link.port}\nKode      ${formatPairCode(code)}',
                        style: const TextStyle(color: Colors.white, height: 1.5)),
                  if (_addresses.length > 1) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (var i = 0; i < _addresses.length; i++)
                          ChoiceChip(
                            label: Text(_addresses[i]),
                            selected: i == _selected,
                            onSelected: (_) => setState(() => _selected = i),
                          ),
                      ],
                    ),
                    const Text('Tidak tersambung? Coba alamat lain.', style: _muted),
                  ],
                  const SizedBox(height: 12),
                  const Text(
                      'Kalau Windows bertanya soal firewall, pilih Izinkan untuk jaringan pribadi.',
                      style: _muted),
                  if (_link.lastSync != null)
                    ValueListenableBuilder<String?>(
                      valueListenable: _link.lastSync!,
                      builder: (context, last, _) => last == null
                          ? const SizedBox.shrink()
                          : Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text('Sinkron terakhir: $last',
                                  style: TextStyle(color: context.accent)),
                            ),
                    ),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: _link.newCode,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Ganti kode (HP lama harus pindai ulang)'),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------- HP

class _PhonePanel extends StatefulWidget {
  final PlayerController controller;
  const _PhonePanel({required this.controller});

  @override
  State<_PhonePanel> createState() => _PhonePanelState();
}

class _PhonePanelState extends State<_PhonePanel> {
  final _link = PcLinkManager.instance;
  final _address = TextEditingController();
  final _code = TextEditingController();
  bool _busy = false;
  String? _status;

  @override
  void dispose() {
    _address.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(Future<String> Function() action) async {
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      final text = await action();
      if (mounted) setState(() => _status = text);
    } catch (e) {
      if (mounted) setState(() => _status = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _connect() {
    final p = PcPairing.fromInput(_address.text, _code.text);
    if (p == null) {
      setState(() => _status = 'Isi alamat (contoh 192.168.1.5:47300) dan kode 8 huruf dari PC.');
      return;
    }
    _run(() => _link.pair(p));
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<PcPairing?>(
      valueListenable: _link.pairing,
      builder: (context, pairing, _) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Sambungkan ke PC', style: _title),
            const SizedBox(height: 6),
            if (pairing == null) ..._unpaired() else ..._paired(pairing),
            if (_busy)
              const Padding(
                padding: EdgeInsets.only(top: 16),
                child: LinearProgressIndicator(),
              ),
            if (_status != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_status!, style: const TextStyle(color: Colors.white)),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _unpaired() => [
        const Text(
            'Lagu disukai, playlist, dan riwayat jadi sama di HP dan PC, dan HP bisa '
            'mengatur lagu di PC.\n\n'
            '1. Di PC: Pengaturan → Hubungkan HP.\n'
            '2. Pindai QR di PC dengan kamera HP, lalu ketuk "Buka di ArchiveMusic".\n'
            'HP dan PC harus di Wi-Fi yang sama.',
            style: _muted),
        const SizedBox(height: 20),
        const Text('Atau ketik manual', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        TextField(
          controller: _address,
          keyboardType: TextInputType.url,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(labelText: 'Alamat PC', hintText: '192.168.1.5:47300'),
        ),
        TextField(
          controller: _code,
          textCapitalization: TextCapitalization.characters,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(labelText: 'Kode', hintText: 'K7QM-2ZXP'),
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: _busy ? null : _connect, child: const Text('Sambungkan')),
      ];

  List<Widget> _paired(PcPairing p) => [
        Text('Tersambung ke ${p.name} (${p.host}:${p.port}). '
            'Sinkron otomatis saat aplikasi dibuka, kalau PC menyala di Wi-Fi yang sama.',
            style: _muted),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _busy ? null : () => _run(_link.syncNow),
          icon: const Icon(Icons.sync_rounded),
          label: const Text('Sinkronkan sekarang'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () {
            final nav = Navigator.of(context);
            nav.pop();
            nav.push(MaterialPageRoute(builder: (_) => const RemoteScreen()));
          },
          icon: const Icon(Icons.settings_remote_rounded),
          label: const Text('Remote PC'),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _busy ? null : _link.unpair,
          child: const Text('Putuskan sambungan', style: TextStyle(color: Colors.redAccent)),
        ),
      ];
}
