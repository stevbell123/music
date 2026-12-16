import 'dart:math';

import '../models/song.dart';
import 'song_text.dart';

class QuizQuestion {
  final Song answer;
  final List<Song> options;
  const QuizQuestion(this.answer, this.options);
}

/// Soal Tebak Lagu dari lagu yang pernah didengar pengguna.
class Quiz {
  Quiz._(this.questions);

  static const questionCount = 10;
  static const optionCount = 4;

  final List<QuizQuestion> questions;

  /// Null kalau lagunya belum cukup untuk pilihan ganda.
  static Quiz? create(Iterable<Song> songs, Random random) {
    final titles = <String>{};
    final pool = [
      for (final s in songs)
        if (s.videoId != null && (s.durationSec ?? 0) >= 60 && titles.add(titleKey(s.title))) s,
    ]..shuffle(random);
    if (pool.length < optionCount) return null;
    return Quiz._([
      for (final answer in pool.take(questionCount))
        QuizQuestion(
          answer,
          [
            answer,
            ...(pool.where((s) => s != answer).toList()..shuffle(random)).take(optionCount - 1),
          ]..shuffle(random),
        ),
    ]);
  }

  /// Makin cepat menjawab makin besar: 100 di awal sampai 50 saat waktu habis.
  static int score(Duration elapsed, Duration limit) {
    final t = (elapsed.inMilliseconds / limit.inMilliseconds).clamp(0.0, 1.0);
    return 100 - (50 * t).round();
  }
}
