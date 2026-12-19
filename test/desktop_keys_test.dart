import 'package:lagu/services/desktop_keys.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<String> log;
  late bool typing;
  late bool song;
  late DesktopKeys keys;

  setUp(() {
    log = [];
    typing = false;
    song = true;
    keys = DesktopKeys.custom(
      togglePlay: () async => log.add('toggle'),
      next: () async => log.add('next'),
      previous: () async => log.add('prev'),
      seekBy: (d) async => log.add('seek ${d.inSeconds}'),
      hasSong: () => song,
      isTyping: () => typing,
    );
  });

  testWidgets('spasi, ctrl+panah, shift+panah', (tester) async {
    HardwareKeyboard.instance.addHandler(keys.handle);
    addTearDown(() => HardwareKeyboard.instance.removeHandler(keys.handle));

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    // Panah polos dibiarkan untuk navigasi biasa.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);

    expect(log, ['toggle', 'next', 'prev', 'seek 10', 'seek -10']);
  });

  testWidgets('diam saat mengetik atau belum ada lagu', (tester) async {
    HardwareKeyboard.instance.addHandler(keys.handle);
    addTearDown(() => HardwareKeyboard.instance.removeHandler(keys.handle));

    typing = true;
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    typing = false;
    song = false;
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(log, isEmpty);
  });
}
