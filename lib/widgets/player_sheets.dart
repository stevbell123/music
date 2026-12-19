import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../player/player_controller.dart';
import 'cover_image.dart';
import 'song_actions.dart';

String formatRemaining(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

/// Pilihan sleep timer.
Future<void> showSleepTimerSheet(BuildContext context, PlayerController c) {
  final timer = c.sleepTimer;
  return showModalBottomSheet(
    context: context,
    backgroundColor: const Color(0xFF181818),
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
    builder: (sheetContext) {
      Widget option(String label, VoidCallback onTap) => ListTile(
            title: Text(label, style: const TextStyle(color: Colors.white)),
            onTap: () {
              onTap();
              Navigator.pop(sheetContext);
            },
          );
      return SafeArea(
        child: ListenableBuilder(
          listenable: timer,
          builder: (context, _) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Text('Sleep timer 🌙',
                    style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Text('Musik mengecil pelan-pelan lalu berhenti sendiri.',
                    style: TextStyle(color: Colors.white54, fontSize: 13)),
              ),
              if (timer.isActive)
                ListTile(
                  leading: const Icon(Icons.timer_off_rounded, color: Colors.redAccent),
                  title: Text(
                      timer.isEndOfTrack
                          ? 'Berhenti di akhir lagu · matikan'
                          : 'Sisa ${formatRemaining(timer.remaining ?? Duration.zero)} · matikan',
                      style: const TextStyle(color: Colors.redAccent)),
                  onTap: () {
                    timer.cancel();
                    Navigator.pop(sheetContext);
                  },
                ),
              for (final m in [5, 15, 30, 45, 60])
                option('$m menit', () => timer.start(Duration(minutes: m))),
              option('Akhir lagu ini', timer.startEndOfTrack),
              const SizedBox(height: 8),
            ],
          ),
        ),
      );
    },
  );
}

/// Daftar antrean berikutnya.
Future<void> showQueueSheet(BuildContext context, PlayerController c) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF181818),
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
    builder: (sheetContext) => SizedBox(
      height: MediaQuery.of(context).size.height * 0.7,
      child: ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          final next = c.upNext;
          final current = c.currentSong;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Text('Antrean',
                    style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
              ),
              SwitchListTile(
                secondary: Icon(Icons.sensors_rounded,
                    color: c.radioEnabled ? context.accent : Colors.white54),
                title: const Text('Radio', style: TextStyle(color: Colors.white)),
                subtitle: const Text('Lanjut ke lagu yang mirip saat antrean habis',
                    style: TextStyle(color: Colors.white54, fontSize: 12)),
                value: c.radioEnabled,
                onChanged: c.setRadio,
              ),
              if (current != null)
                ListTile(
                  leading: CoverImage(url: current.artUrl, fallbackTitle: current.title, size: 44),
                  title: Text(current.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: context.accent, fontWeight: FontWeight.w600)),
                  subtitle: const Text('Sedang diputar',
                      style: TextStyle(color: Colors.white54, fontSize: 12)),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                    next.isNotEmpty
                        ? 'Berikutnya'
                        : c.radioLoading
                            ? 'Mencari lagu yang mirip...'
                            : 'Belum ada lagu berikutnya',
                    style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
              ),
              if (next.length > 1)
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: Text('Seret ≡ untuk mengatur urutan, usap ke samping untuk menghapus',
                      style: TextStyle(color: Colors.white38, fontSize: 12)),
                ),
              Expanded(
                child: ReorderableListView.builder(
                  buildDefaultDragHandles: false,
                  itemCount: next.length,
                  onReorder: (from, to) => c.moveInQueue(from, to > from ? to - 1 : to),
                  itemBuilder: (context, i) {
                    final s = next[i];
                    // Indeks ikut jadi kunci: lagu yang sama bisa masuk antrean dua kali.
                    final key = ValueKey('${s.key}#$i');
                    return Dismissible(
                      key: key,
                      background: Container(color: Colors.redAccent.withValues(alpha: 0.6)),
                      onDismissed: (_) => c.removeFromQueueAt(i),
                      child: ListTile(
                        leading: CoverImage(url: s.artUrl, fallbackTitle: s.title, size: 44),
                        title: Text(s.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white)),
                        subtitle: Text(c.isFromRadio(s) ? '${s.artist} · radio' : s.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white54, fontSize: 12)),
                        onTap: () => guarded(context, () => c.playFromQueue(i)),
                        trailing: ReorderableDragStartListener(
                          index: i,
                          child: const Padding(
                            padding: EdgeInsets.all(8),
                            child: Icon(Icons.drag_handle_rounded, color: Colors.white38),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}
