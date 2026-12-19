import 'dart:async';

import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../services/pc_link.dart';
import '../services/pc_link_manager.dart';
import '../widgets/cover_image.dart';

/// HP sebagai remote ArchiveMusic di PC. Status diambil tiap detik hanya
/// selama layar ini terbuka.
class RemoteScreen extends StatefulWidget {
  const RemoteScreen({super.key});

  @override
  State<RemoteScreen> createState() => _RemoteScreenState();
}

class _RemoteScreenState extends State<RemoteScreen> {
  PcLinkClient? _client;
  Timer? _timer;
  RemoteState? _state;
  String? _error;
  double? _dragMs;
  bool _polling = false;

  @override
  void initState() {
    super.initState();
    _client = PcLinkManager.instance.client();
    _poll();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _poll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _client?.close();
    super.dispose();
  }

  Future<void> _poll() async {
    final client = _client;
    if (client == null || _polling) return;
    _polling = true;
    try {
      final s = await client.state();
      if (mounted) {
        setState(() {
          _state = s;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      _polling = false;
    }
  }

  Future<void> _send(String cmd, [Map<String, dynamic> args = const {}]) async {
    final client = _client;
    if (client == null) return;
    try {
      final s = await client.command(cmd, args);
      if (mounted) {
        setState(() {
          _state = s;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  static String _fmt(Duration d) =>
      '${d.inMinutes}:${d.inSeconds.remainder(60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final s = _state;
    final name = PcLinkManager.instance.pairing.value?.name ?? 'PC';
    return Scaffold(
      backgroundColor: const Color(0xFF0E0E0E),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text('Remote · $name'),
      ),
      body: _client == null
          ? const Center(child: Text('Belum tersambung ke PC', style: TextStyle(color: Colors.white70)))
          : Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
              child: Column(
                children: [
                  if (_error != null)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                          color: Colors.redAccent.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8)),
                      child: Text(_error!, style: const TextStyle(color: Colors.white)),
                    ),
                  const Spacer(),
                  LayoutBuilder(
                    builder: (context, box) => CoverImage(
                      url: s?.artUrl,
                      fallbackTitle: s?.title ?? 'ArchiveMusic',
                      size: box.maxWidth.clamp(120.0, 320.0),
                      radius: 12,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(s?.title ?? (s == null ? 'Menghubungi PC...' : 'Belum ada lagu di PC'),
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(s?.artist ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white60, fontSize: 15)),
                  const SizedBox(height: 16),
                  if (s != null && s.hasSong) _seekBar(s),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      IconButton(
                        iconSize: 28,
                        tooltip: 'Suka',
                        icon: Icon(
                            s?.favorite == true ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                            color: s?.favorite == true ? context.accent : Colors.white70),
                        onPressed: s?.hasSong == true ? () => _send('favorite') : null,
                      ),
                      IconButton(
                        iconSize: 44,
                        icon: const Icon(Icons.skip_previous_rounded, color: Colors.white),
                        onPressed: s?.hasSong == true ? () => _send('previous') : null,
                      ),
                      Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: context.accent),
                        child: s?.loading == true
                            ? const Padding(
                                padding: EdgeInsets.all(22),
                                child: CircularProgressIndicator(color: Colors.black, strokeWidth: 3),
                              )
                            : IconButton(
                                iconSize: 40,
                                icon: Icon(s?.playing == true ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                    color: Colors.black),
                                onPressed: s?.hasSong == true ? () => _send('toggle') : null,
                              ),
                      ),
                      IconButton(
                        iconSize: 44,
                        icon: Icon(Icons.skip_next_rounded,
                            color: s?.hasNext == true ? Colors.white : Colors.white30),
                        onPressed: s?.hasNext == true ? () => _send('next') : null,
                      ),
                      const SizedBox(width: 48),
                    ],
                  ),
                  const Spacer(),
                ],
              ),
            ),
    );
  }

  Widget _seekBar(RemoteState s) {
    final max = s.duration.inMilliseconds > 0 ? s.duration.inMilliseconds.toDouble() : 1.0;
    final value = (_dragMs ?? s.position.inMilliseconds.toDouble()).clamp(0.0, max);
    return Column(
      children: [
        Slider(
          min: 0,
          max: max,
          value: value,
          activeColor: Colors.white,
          inactiveColor: Colors.white24,
          onChanged: (v) => setState(() => _dragMs = v),
          onChangeEnd: (v) {
            setState(() => _dragMs = null);
            _send('seek', {'ms': v.toInt()});
          },
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(_fmt(Duration(milliseconds: value.toInt())),
                style: const TextStyle(color: Colors.white54, fontSize: 12)),
            Text(_fmt(s.duration), style: const TextStyle(color: Colors.white54, fontSize: 12)),
          ],
        ),
      ],
    );
  }
}
