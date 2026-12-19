import 'package:flutter_test/flutter_test.dart';
import 'package:lagu/models/equalizer_settings.dart';
import 'package:lagu/player/desktop_audio_filter.dart';

void main() {
  test('mati atau datar = tanpa filter', () {
    expect(buildDesktopAudioFilter(const EqualizerSettings()), '');
    expect(buildDesktopAudioFilter(const EqualizerSettings(enabled: true)), '');
  });

  test('pita yang diubah + bass, diawali format float planar', () {
    final f = buildDesktopAudioFilter(
        const EqualizerSettings(enabled: true, gains: [6, 0, 0, -3, 0], bass: 0.5));
    expect(
        f,
        'format=format=floatp,lavfi=[equalizer=f=60:t=o:w=1.5:g=6.0,'
        'equalizer=f=3600:t=o:w=1.5:g=-3.0,equalizer=f=80:t=o:w=2:g=4.0]');
  });
}
