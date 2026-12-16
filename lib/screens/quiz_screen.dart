import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../core/theme/app_theme.dart';
import '../models/song.dart';
import '../player/chunked_audio_source.dart';
import '../player/player_controller.dart';
import '../services/quiz.dart';
import '../services/youtube_source.dart';
import '../widgets/cover_image.dart';

/// Tebak Lagu: dengar potongan lagu dari riwayatmu, pilih judulnya.
class QuizScreen extends StatefulWidget {
  final PlayerController controller;
  const QuizScreen({super.key, required this.controller});

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

enum _Phase { intro, loading, playing, answered, done }

class _QuizScreenState extends State<QuizScreen> with SingleTickerProviderStateMixin {
  static const _limit = Duration(seconds: 12);

  final Random _random = Random();
  late final AnimationController _timer =
      AnimationController(vsync: this, duration: _limit)
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed) _answer(null);
        });

  AudioPlayer? _player;
  Quiz? _quiz;
  _Phase _phase = _Phase.intro;
  int _index = 0;
  int _score = 0;
  int _correct = 0;
  int _best = 0;
  int _lastPoints = 0;
  bool _newBest = false;
  Song? _picked;

  PlayerController get _c => widget.controller;
  QuizQuestion get _question => _quiz!.questions[_index];

  @override
  void initState() {
    super.initState();
    _c.storage.loadQuizBest().then((best) {
      if (mounted) setState(() => _best = best);
    });
  }

  @override
  void dispose() {
    _timer.dispose();
    _player?.dispose();
    super.dispose();
  }

  void _start() {
    final quiz = Quiz.create([..._c.favorites, ..._c.recentSongs(limit: 150)], _random);
    if (quiz == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Dengarkan minimal 4 lagu dulu, baru bisa main.')));
      return;
    }
    _c.pause();
    setState(() {
      _quiz = quiz;
      _index = 0;
      _score = 0;
      _correct = 0;
      _newBest = false;
    });
    _playQuestion();
  }

  Future<void> _playQuestion() async {
    final song = _question.answer;
    setState(() {
      _phase = _Phase.loading;
      _picked = null;
    });
    try {
      final player = _player ??= AudioPlayer();
      // Mulai di 25-65% lagu: biasanya sudah masuk vokal/reff.
      final start = Duration(
          seconds: (song.durationSec! * (0.25 + _random.nextDouble() * 0.4)).round());
      await player
          .setAudioSource(await _audio(song), initialPosition: start)
          .timeout(const Duration(seconds: 20));
      if (!mounted) return;
      unawaited(player.play());
      setState(() => _phase = _Phase.playing);
      _timer.forward(from: 0);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Lagu ini gagal dimuat, dilewati.'), duration: Duration(seconds: 2)));
      _next();
    }
  }

  Future<AudioSource> _audio(Song song) async {
    final saved = _c.offline.entryFor(song);
    if (saved != null) return AudioSource.file(saved.path);
    final stream = await _c.source
        .resolve(song, AudioQuality.saver)
        .timeout(const Duration(seconds: 20));
    return ChunkedAudioSource(
      Uri.parse(stream.url),
      length: stream.contentLength,
      contentType: stream.mimeType,
      headers: stream.headers,
      // Hanya butuh belasan detik: potongan kecil supaya hemat kuota.
      chunkSize: 128 * 1024,
      burstChunks: 1,
    );
  }

  /// [song] null = waktu habis.
  Future<void> _answer(Song? song) async {
    if (_phase != _Phase.playing) return;
    _timer.stop();
    final right = song == _question.answer;
    setState(() {
      _phase = _Phase.answered;
      _picked = song;
      _lastPoints = right ? Quiz.score(_limit * _timer.value, _limit) : 0;
      _score += _lastPoints;
      if (right) _correct++;
    });
    final index = _index;
    await Future<void>.delayed(const Duration(milliseconds: 2200));
    if (mounted && _phase == _Phase.answered && index == _index) _next();
  }

  Future<void> _next() async {
    await _player?.pause();
    if (!mounted) return;
    if (_index + 1 < _quiz!.questions.length) {
      _index++;
      return _playQuestion();
    }
    setState(() {
      _phase = _Phase.done;
      _newBest = _score > _best;
      if (_newBest) _best = _score;
    });
    if (_newBest) await _c.storage.saveQuizBest(_best);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0A),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: const Text('Tebak Lagu'),
        actions: [
          if (_phase != _Phase.intro && _phase != _Phase.done)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Text('$_score poin',
                    style: TextStyle(color: context.accent, fontWeight: FontWeight.bold)),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: switch (_phase) {
            _Phase.intro => _message(
                '🎵',
                'Seberapa kenal kamu dengan lagumu?',
                'Dengar potongan lagu dari riwayatmu, lalu pilih judulnya. '
                    'Makin cepat makin besar poinnya.',
                'Mulai'),
            _Phase.done => _message(
                _newBest ? '🏆' : '🎧',
                '$_score poin',
                '$_correct dari ${_quiz!.questions.length} benar'
                    '${_newBest ? '\nRekor baru!' : ''}',
                'Main lagi'),
            _ => _game(),
          },
        ),
      ),
    );
  }

  Widget _message(String emoji, String title, String text, String action) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(emoji, style: const TextStyle(fontSize: 64)),
          const SizedBox(height: 16),
          Text(title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text(text,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, height: 1.5)),
          if (_best > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Rekor: $_best', style: const TextStyle(color: Colors.white38)),
            ),
          const SizedBox(height: 24),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: context.accent,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 14)),
            onPressed: _start,
            child: Text(action, style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _game() {
    final answered = _phase == _Phase.answered;
    final answer = _question.answer;
    return Column(
      children: [
        Text('Lagu ${_index + 1} dari ${_quiz!.questions.length}',
            style: const TextStyle(color: Colors.white54)),
        const SizedBox(height: 12),
        AnimatedBuilder(
          animation: _timer,
          builder: (context, _) => LinearProgressIndicator(
            value: _phase == _Phase.loading ? null : 1 - _timer.value,
            minHeight: 6,
            borderRadius: BorderRadius.circular(3),
            backgroundColor: Colors.white12,
          ),
        ),
        Expanded(
          child: Center(
            child: answered
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CoverImage(url: answer.artUrl, fallbackTitle: answer.title, size: 140),
                      const SizedBox(height: 12),
                      Text(
                          _lastPoints > 0
                              ? 'Benar! +$_lastPoints'
                              : _picked == null
                                  ? 'Waktu habis'
                                  : 'Belum tepat',
                          style: const TextStyle(
                              color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                    ],
                  )
                : const Icon(Icons.graphic_eq_rounded, size: 110, color: Colors.white24),
          ),
        ),
        for (final option in _question.options)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: _optionButton(option, answered),
          ),
      ],
    );
  }

  Widget _optionButton(Song option, bool answered) {
    final right = option == _question.answer;
    final color = !answered
        ? const Color(0xFF1E1E1E)
        : right
            ? const Color(0xFF2E7D32)
            : option == _picked
                ? const Color(0xFFC62828)
                : const Color(0xFF1E1E1E);
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        title: Text(option.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
        subtitle: Text(option.artist,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white60, fontSize: 12)),
        trailing: answered && right
            ? const Icon(Icons.check_rounded, color: Colors.white)
            : answered && option == _picked
                ? const Icon(Icons.close_rounded, color: Colors.white)
                : null,
        onTap: _phase == _Phase.playing ? () => _answer(option) : null,
      ),
    );
  }
}
