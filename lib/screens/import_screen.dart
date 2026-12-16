import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../models/song.dart';
import '../player/player_controller.dart';
import '../services/spotify_import.dart';
import '../widgets/ambient_background.dart';

/// Impor playlist Spotify: tempel link publik atau pilih file CSV
/// dari exportify.app, lalu tiap lagu dicocokkan ke YouTube Music.
class ImportScreen extends StatefulWidget {
  final PlayerController controller;
  const ImportScreen({super.key, required this.controller});

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

enum _Stage { input, preview, importing, done }

class _ImportScreenState extends State<ImportScreen> {
  late final SpotifyImporter _importer = SpotifyImporter(widget.controller.source);
  final TextEditingController _link = TextEditingController();

  _Stage _stage = _Stage.input;
  bool _fetching = false;
  String? _error;
  ImportSource? _source;
  int _done = 0;
  final List<ImportTrack> _notFound = [];
  String? _createdName;
  bool _cancelled = false;

  @override
  void dispose() {
    _cancelled = true;
    _link.dispose();
    super.dispose();
  }

  Future<void> _fetchLink() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _fetching = true;
      _error = null;
    });
    try {
      final source = await _importer.fromLink(_link.text);
      if (!mounted) return;
      setState(() {
        _source = source;
        _stage = _Stage.preview;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _fetching = false);
    }
  }

  Future<void> _pickCsv() async {
    setState(() => _error = null);
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['csv'],
        withData: true,
      );
      final file = result?.files.single;
      if (file == null || file.bytes == null) return;
      final name = file.name.replaceAll(RegExp(r'\.csv$', caseSensitive: false), '');
      final source = _importer.fromCsv(name, utf8.decode(file.bytes!, allowMalformed: true));
      if (!mounted) return;
      setState(() {
        _source = source;
        _stage = _Stage.preview;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _startImport() async {
    final source = _source!;
    setState(() {
      _stage = _Stage.importing;
      _done = 0;
      _notFound.clear();
    });

    final results = List<Song?>.filled(source.tracks.length, null);
    var next = 0;
    // 3 pencarian sekaligus: cepat tapi tidak membebani HP/jaringan.
    Future<void> worker() async {
      while (!_cancelled) {
        final i = next++;
        if (i >= source.tracks.length) return;
        try {
          results[i] = await _importer.match(source.tracks[i]);
        } catch (_) {
          results[i] = null;
        }
        if (results[i] == null) _notFound.add(source.tracks[i]);
        if (mounted) setState(() => _done++);
      }
    }

    await Future.wait([worker(), worker(), worker()]);
    if (_cancelled) return;

    // Buang duplikat, pertahankan urutan asli.
    final seen = <String>{};
    final songs = results.whereType<Song>().where((s) => seen.add(s.key)).toList();
    final name = await widget.controller.createPlaylist(source.name, songs: songs);
    if (mounted) {
      setState(() {
        _createdName = name;
        _stage = _Stage.done;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AmbientBackground(
      colors: widget.controller.themeColors,
      child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: const Text('Impor dari Spotify'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: switch (_stage) {
            _Stage.input => _buildInput(),
            _Stage.preview => _buildPreview(),
            _Stage.importing => _buildProgress(),
            _Stage.done => _buildDone(),
          },
        ),
      ),
      ),
    );
  }

  Widget _buildInput() {
    return ListView(
      children: [
        const Text('Tempel link playlist atau album Spotify',
            style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        const Text('Buka Spotify → playlist → ⋯ → Bagikan → Salin link.',
            style: TextStyle(color: Colors.white54, fontSize: 13)),
        const SizedBox(height: 12),
        TextField(
          controller: _link,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: 'https://open.spotify.com/playlist/...',
            hintStyle: const TextStyle(color: Colors.white30),
            filled: true,
            fillColor: Colors.white.withValues(alpha: 0.08),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
          ),
          onSubmitted: (_) => _fetchLink(),
        ),
        const SizedBox(height: 12),
        FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF1DB954), foregroundColor: Colors.black),
          onPressed: _fetching ? null : _fetchLink,
          child: _fetching
              ? const SizedBox(
                  width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Ambil playlist', style: TextStyle(fontWeight: FontWeight.bold)),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(_error!, style: const TextStyle(color: Colors.redAccent)),
          ),
        const SizedBox(height: 32),
        const Divider(color: Colors.white12),
        const SizedBox(height: 16),
        const Text('Playlist pribadi atau sangat panjang?',
            style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        const Text(
            'Lewat link, Spotify hanya memberikan playlist publik dan kadang tidak semua lagu '
            'untuk playlist yang sangat panjang. Sebagai gantinya, ekspor dulu ke CSV di '
            'exportify.app (login Spotify di browser), lalu pilih file-nya di sini.',
            style: TextStyle(color: Colors.white54, fontSize: 13, height: 1.4)),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white, side: const BorderSide(color: Colors.white30)),
          onPressed: _pickCsv,
          icon: const Icon(Icons.upload_file_rounded),
          label: const Text('Pilih file CSV'),
        ),
      ],
    );
  }

  Widget _buildPreview() {
    final s = _source!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(s.name,
            style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
        Text('${s.tracks.length} lagu ditemukan',
            style: const TextStyle(color: Colors.white54)),
        const SizedBox(height: 12),
        Expanded(
          child: ListView.builder(
            itemCount: s.tracks.length,
            itemBuilder: (context, i) => ListTile(
              dense: true,
              leading: Text('${i + 1}', style: const TextStyle(color: Colors.white38)),
              title: Text(s.tracks[i].title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white)),
              subtitle: Text(s.tracks[i].artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white54)),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            TextButton(
              onPressed: () => setState(() => _stage = _Stage.input),
              child: const Text('Kembali', style: TextStyle(color: Colors.white70)),
            ),
            const Spacer(),
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: context.accent, foregroundColor: Colors.black),
              onPressed: _startImport,
              child: const Text('Mulai impor', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildProgress() {
    final total = _source!.tracks.length;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 120,
            height: 120,
            child: CircularProgressIndicator(
              value: total == 0 ? null : _done / total,
              strokeWidth: 8,
              color: context.accent,
              backgroundColor: Colors.white12,
            ),
          ),
          const SizedBox(height: 24),
          Text('$_done / $total lagu',
              style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          const Text('Mencocokkan ke YouTube Music…', style: TextStyle(color: Colors.white54)),
          const SizedBox(height: 4),
          const Text('Jangan tutup layar ini.', style: TextStyle(color: Colors.white38, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _buildDone() {
    final total = _source!.tracks.length;
    final ok = total - _notFound.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.check_circle_rounded, color: context.accent, size: 56),
        const SizedBox(height: 12),
        Text('Selesai! "$_createdName" dibuat',
            style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
        Text('$ok dari $total lagu berhasil diimpor.',
            style: const TextStyle(color: Colors.white70)),
        if (_notFound.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text('Tidak ditemukan:', style: TextStyle(color: Colors.white54)),
          Expanded(
            child: ListView(
              children: _notFound
                  .map((t) => Text('• ${t.title} - ${t.artist}',
                      style: const TextStyle(color: Colors.white38, height: 1.6)))
                  .toList(),
            ),
          ),
        ] else
          const Spacer(),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: context.accent, foregroundColor: Colors.black),
            onPressed: () => Navigator.pop(context),
            child: const Text('Lihat di Koleksi', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ),
      ],
    );
  }
}
