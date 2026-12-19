import 'package:flutter_test/flutter_test.dart';
import 'package:lagu/services/metadata_service.dart';

void main() {
  test('baris aktif (dengan majuan 200 ms)', () {
    final lines = Lyrics.parseLrc('[00:05.00] satu\n[00:10.00] dua\n[00:15.00] tiga')!;
    expect(Lyrics.indexAt(Duration.zero, lines), -1);
    expect(Lyrics.indexAt(const Duration(milliseconds: 4850), lines), 0);
    expect(Lyrics.indexAt(const Duration(seconds: 12), lines), 1);
    expect(Lyrics.indexAt(const Duration(minutes: 3), lines), 2);
  });
}
