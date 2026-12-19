import '../models/equalizer_settings.dart';

/// Frekuensi tengah pita equalizer (sama dengan [EqualizerSettings.bandLabels]).
const desktopEqualizerFrequencies = [60, 230, 910, 3600, 14000];

/// Filter audio mpv (properti `af`) untuk equalizer versi PC.
///
/// libmpv di media_kit_libs_windows_audio dibuat minimalis: dari filter
/// FFmpeg hanya `equalizer` yang ada (bass, lowshelf, silenceremove, dll.
/// tidak ada), jadi bass boost juga memakai `equalizer` di nada rendah.
/// Pengubah format FFmpeg juga tidak ada, jadi audio diubah ke float planar
/// lebih dulu oleh filter `format` bawaan mpv; tanpa itu graf gagal dibuat.
/// String kosong = tanpa filter (tidak ada beban tambahan).
String buildDesktopAudioFilter(EqualizerSettings eq) {
  if (!eq.enabled) return '';
  final parts = <String>[];
  for (var i = 0; i < desktopEqualizerFrequencies.length && i < eq.gains.length; i++) {
    final gain = eq.gains[i].clamp(-15.0, 15.0);
    if (gain.abs() < 0.1) continue;
    // Lebar 1,5 oktaf supaya pita yang bersebelahan menyambung halus.
    parts.add('equalizer=f=${desktopEqualizerFrequencies[i]}:t=o:w=1.5'
        ':g=${gain.toStringAsFixed(1)}');
  }
  if (eq.bass > 0.01) {
    parts.add('equalizer=f=80:t=o:w=2:g=${(eq.bass.clamp(0.0, 1.0) * 8).toStringAsFixed(1)}');
  }
  return parts.isEmpty ? '' : 'format=format=floatp,lavfi=[${parts.join(',')}]';
}
