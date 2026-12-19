import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../player/player_controller.dart';
import '../services/desktop_window.dart';
import '../services/offline_store.dart';
import '../services/pc_link.dart';
import '../services/pc_link_manager.dart';
import '../services/update_service.dart';
import '../services/youtube_source.dart';
import 'backup_actions.dart';
import 'equalizer_sheet.dart';
import 'pc_link_sheet.dart';
import 'update_dialog.dart';

/// Pengaturan: kualitas audio, tes sumber, info versi, cek update.
class SettingsSheet extends StatefulWidget {
  final PlayerController controller;
  final UpdateService updates;
  const SettingsSheet({super.key, required this.controller, required this.updates});

  @override
  State<SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<SettingsSheet> {
  String _appVersion = '...';
  String _extractorVersion = '...';
  String? _testResult;
  bool _testing = false;
  bool _checkingUpdate = false;

  PlayerController get _c => widget.controller;

  /// Versi PC: tanpa equalizer & lewati hening (belum didukung pemutarnya).
  bool get _pc => YoutubeSource.isWindows;

  @override
  void initState() {
    super.initState();
    _loadVersions();
  }

  Future<void> _loadVersions() async {
    final app = await widget.updates.currentVersion();
    final ext = await _c.source.extractorVersion();
    if (mounted) {
      setState(() {
        _appVersion = app;
        _extractorVersion = ext;
      });
    }
  }

  /// Cari satu lagu lalu ambil link audionya, tanpa memutar.
  Future<void> _testSource() async {
    setState(() {
      _testing = true;
      _testResult = null;
    });
    final sw = Stopwatch()..start();
    String result;
    try {
      final songs = await _c.source.search('Coldplay Yellow');
      if (songs.isEmpty) {
        result = '❌ Pencarian berhasil tapi hasilnya kosong.';
      } else {
        final quality = await _c.effectiveQuality();
        final stream = await _c.source.resolve(songs.first, quality);
        result = '✅ Berhasil (${sw.elapsedMilliseconds} ms)\n'
            '${songs.length} hasil, contoh: ${songs.first.title} - ${songs.first.artist}\n'
            'Audio: ${stream.format} · ${stream.bitrateKbps} kbps (mode ${quality.name})';
      }
    } catch (e) {
      result = '❌ Gagal: $e';
    }
    if (mounted) {
      setState(() {
        _testing = false;
        _testResult = result;
      });
    }
  }

  Future<void> _checkUpdate() async {
    setState(() => _checkingUpdate = true);
    final update = await widget.updates.check();
    if (!mounted) return;
    setState(() => _checkingUpdate = false);
    if (update == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Sudah versi terbaru'), duration: Duration(seconds: 2)));
    } else {
      showUpdateDialog(context, update);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: ListenableBuilder(
          listenable: Listenable.merge([_c, _c.offline]),
          builder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 5,
                  decoration: BoxDecoration(
                      color: Colors.white24, borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 16),
              const Text('Pengaturan',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white)),
              const SizedBox(height: 16),
              const Text('Kualitas audio',
                  style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
              _qualityTile(AudioQuality.auto, 'Otomatis (disarankan)',
                  'Wi-Fi: Tinggi · Data seluler: Seimbang'),
              _qualityTile(AudioQuality.high, 'Tinggi',
                  '±130 kbps Opus · ±1 MB/menit · ±55–60 MB/jam'),
              _qualityTile(AudioQuality.balanced, 'Seimbang',
                  '±70 kbps Opus · ±0,5 MB/menit · ±30 MB/jam · tetap jernih'),
              _qualityTile(AudioQuality.saver, 'Hemat kuota',
                  '±50 kbps · ±0,4 MB/menit · ±22 MB/jam'),
              const Padding(
                padding: EdgeInsets.only(left: 16, bottom: 8),
                child: Text('Berlaku untuk lagu berikutnya yang diputar.',
                    style: TextStyle(color: Colors.white38, fontSize: 12)),
              ),
              const Divider(color: Colors.white12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: Icon(Icons.sensors_rounded, color: context.accent),
                title: const Text('Radio', style: TextStyle(color: Colors.white)),
                subtitle: const Text('Lanjut ke lagu yang mirip saat antrean habis',
                    style: TextStyle(color: Colors.white54, fontSize: 12)),
                value: _c.radioEnabled,
                onChanged: _c.setRadio,
              ),
              if (_pc && DesktopWindow.instance.trayReady)
                ValueListenableBuilder<bool>(
                  valueListenable: DesktopWindow.instance.closeToTray,
                  builder: (context, value, _) => _switch(
                    Icons.move_to_inbox_rounded,
                    'Tutup ke tray',
                    'Tombol tutup menyembunyikan jendela; musik tetap jalan. '
                        'Keluar lewat ikon di pojok kanan bawah.',
                    value,
                    DesktopWindow.instance.setCloseToTray,
                  ),
                ),
              _tile(
                Icons.equalizer_rounded,
                'Equalizer',
                _c.equalizer.enabled
                    ? 'Nyala · ${_c.equalizer.presetName ?? 'Atur sendiri'}'
                    : 'Mati',
                () => showEqualizerSheet(context, _c),
              ),
              _switch(
                Icons.volume_down_alt,
                'Ratakan volume',
                'Lagu yang terlalu keras dikecilkan, seperti di YouTube Music',
                _c.normalizeVolume,
                _c.setNormalizeVolume,
              ),
              if (!_pc)
                _switch(
                  Icons.fast_forward_rounded,
                  'Lewati hening',
                  'Bagian sunyi di awal, akhir, atau tengah lagu dilompati',
                  _c.skipSilence,
                  _c.setSkipSilence,
                ),
              if (_c.offline.available) ...[
                const Divider(color: Colors.white12),
                _smartSection(),
                _cacheSection(),
              ],
              const Divider(color: Colors.white12),
              ValueListenableBuilder<PcPairing?>(
                valueListenable: PcLinkManager.instance.pairing,
                builder: (context, pairing, _) => _tile(
                  _pc ? Icons.phone_android_rounded : Icons.computer_rounded,
                  _pc ? 'Hubungkan HP' : 'Sambungkan ke PC',
                  _pc
                      ? 'Sinkron koleksi dengan HP dan jadikan HP remote, lewat Wi-Fi'
                      : pairing == null
                          ? 'Koleksi sama di HP & PC, dan atur lagu di PC dari HP'
                          : 'Tersambung ke ${pairing.name} · sinkron & remote',
                  () => showPcLinkSheet(context, _c),
                ),
              ),
              _tile(Icons.save_alt_rounded, 'Cadangkan data',
                  'Simpan favorit, playlist, dan riwayat ke satu file',
                  () => backupLibrary(context, _c)),
              _tile(Icons.settings_backup_restore_rounded, 'Pulihkan data',
                  'Gabungkan dari file cadangan, tidak ada yang dihapus',
                  () => restoreLibrary(context, _c)),
              _switch(
                Icons.event_repeat_rounded,
                'Cadangan otomatis',
                _backupStatus(),
                _c.autoBackup,
                _c.setAutoBackup,
              ),
              _tile(Icons.download_for_offline_rounded,
                  'Cadangkan sekarang ke ${_pc ? 'Dokumen' : 'Download'}',
                  'File tetap ada walau aplikasi di-uninstall', _backupNow),
              const Divider(color: Colors.white12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.network_check_rounded, color: context.accent),
                title: const Text('Tes sumber audio', style: TextStyle(color: Colors.white)),
                subtitle: const Text('Cek apakah pencarian & audio YouTube jalan di HP ini',
                    style: TextStyle(color: Colors.white54, fontSize: 12)),
                trailing: _testing
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: context.accent))
                    : null,
                onTap: _testing ? null : _testSource,
              ),
              if (_testResult != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                      color: Colors.white10, borderRadius: BorderRadius.circular(8)),
                  child: SelectableText(_testResult!,
                      style: const TextStyle(color: Colors.white, fontSize: 13)),
                ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.history_toggle_off_rounded, color: context.accent),
                title: const Text('Hapus riwayat putar', style: TextStyle(color: Colors.white)),
                subtitle: const Text('Rekap dan rekomendasi dimulai dari awal',
                    style: TextStyle(color: Colors.white54, fontSize: 12)),
                onTap: () async {
                  await _c.clearHistory();
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Riwayat dihapus'), duration: Duration(seconds: 2)));
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.system_update_rounded, color: context.accent),
                title: const Text('Cek update', style: TextStyle(color: Colors.white)),
                subtitle: Text('Aplikasi $_appVersion · NewPipeExtractor $_extractorVersion',
                    style: const TextStyle(color: Colors.white54, fontSize: 12)),
                trailing: _checkingUpdate
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: context.accent))
                    : null,
                onTap: _checkingUpdate ? null : _checkUpdate,
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _backupStatus() {
    final at = _c.lastBackupAt;
    final last = at == null
        ? 'belum pernah'
        : '${at.day}/${at.month}/${at.year}';
    final folder = _pc ? r'Dokumen\ArchiveMusic' : 'Download/ArchiveMusic';
    return 'Tiap minggu ke folder $folder · terakhir: $last';
  }

  Future<void> _backupNow() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final path = await _c.runAutoBackup(force: true);
      messenger.showSnackBar(SnackBar(
          content: Text('Cadangan tersimpan di $path'), duration: const Duration(seconds: 4)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(
          content: Text('$e'),
          backgroundColor: Colors.redAccent,
          duration: const Duration(seconds: 4)));
    }
  }

  Widget _switch(IconData icon, String title, String subtitle, bool value,
          ValueChanged<bool> onChanged) =>
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        secondary: Icon(icon, color: context.accent),
        title: Text(title, style: const TextStyle(color: Colors.white)),
        subtitle: Text(subtitle, style: const TextStyle(color: Colors.white54, fontSize: 12)),
        value: value,
        onChanged: onChanged,
      );

  static const _smartChoices = {
    0: 'Mati',
    512 * 1024 * 1024: '500 MB',
    1024 * 1024 * 1024: '1 GB',
    2048 * 1024 * 1024: '2 GB',
    4096 * 1024 * 1024: '4 GB',
  };

  /// Unduh pintar: favorit & lagu tersering diunduh otomatis lewat Wi-Fi.
  Widget _smartSection() {
    final offline = _c.offline;
    final on = offline.smartLimit > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.auto_awesome_rounded, color: context.accent),
          title: const Text('Unduh pintar', style: TextStyle(color: Colors.white)),
          subtitle: Text(
              on
                  ? 'Favorit dan 50 lagu tersering diunduh otomatis${_pc ? '' : ' lewat Wi-Fi'}. '
                      'Sekarang ${offline.smartCount} lagu · ${formatBytes(offline.smartBytes)}.'
                  : 'Favorit dan 50 lagu tersering diunduh otomatis${_pc ? '' : ' lewat Wi-Fi'}, '
                      'jadi tetap bisa diputar tanpa internet.',
              style: const TextStyle(color: Colors.white54, fontSize: 12)),
        ),
        Wrap(
          spacing: 8,
          children: [
            for (final choice in _smartChoices.entries)
              ChoiceChip(
                label: Text(choice.value),
                selected: offline.smartLimit == choice.key,
                showCheckmark: false,
                selectedColor: context.accent,
                backgroundColor: Colors.white10,
                side: BorderSide.none,
                labelStyle: TextStyle(
                    color: offline.smartLimit == choice.key ? Colors.black : Colors.white),
                onSelected: (_) => _c.setSmartDownloadLimit(choice.key),
              ),
          ],
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _tile(IconData icon, String title, String subtitle, VoidCallback onTap) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon, color: context.accent),
        title: Text(title, style: const TextStyle(color: Colors.white)),
        subtitle: Text(subtitle, style: const TextStyle(color: Colors.white54, fontSize: 12)),
        onTap: onTap,
      );

  static const _cacheChoices = {
    0: 'Mati',
    100 * 1024 * 1024: '100 MB',
    OfflineStore.defaultCacheLimit: '300 MB',
    1024 * 1024 * 1024: '1 GB',
  };

  Widget _cacheSection() {
    final offline = _c.offline;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.cached_rounded, color: context.accent),
          title: const Text('Cache lagu', style: TextStyle(color: Colors.white)),
          subtitle: Text(
              'Lagu yang selesai diputar disimpan, jadi putar ulang tidak memakai kuota. '
              'Terpakai ${formatBytes(offline.cacheBytes)}.',
              style: const TextStyle(color: Colors.white54, fontSize: 12)),
          trailing: TextButton(
            onPressed: offline.cacheBytes == 0 ? null : offline.clearCache,
            child: const Text('Kosongkan'),
          ),
        ),
        Wrap(
          spacing: 8,
          children: [
            for (final choice in _cacheChoices.entries)
              ChoiceChip(
                label: Text(choice.value),
                selected: offline.cacheLimit == choice.key,
                showCheckmark: false,
                selectedColor: context.accent,
                backgroundColor: Colors.white10,
                side: BorderSide.none,
                labelStyle: TextStyle(
                    color: offline.cacheLimit == choice.key ? Colors.black : Colors.white),
                onSelected: (_) => offline.setCacheLimit(choice.key),
              ),
          ],
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _qualityTile(AudioQuality value, String title, String subtitle) {
    final selected = _c.quality == value;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
        color: selected ? context.accent : Colors.white54,
      ),
      title: Text(title, style: const TextStyle(color: Colors.white)),
      subtitle: Text(subtitle, style: const TextStyle(color: Colors.white54, fontSize: 12)),
      onTap: () => _c.setQuality(value),
    );
  }
}
