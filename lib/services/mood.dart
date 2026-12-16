import 'package:flutter/material.dart';

/// Mood Beranda yang berubah sesuai jam.
class Mood {
  final String id;
  final String title;
  final String subtitle;
  final String emoji;
  final String query;
  final List<Color> colors;

  const Mood({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.emoji,
    required this.query,
    required this.colors,
  });

  static const pagi = Mood(
    id: 'pagi',
    title: 'Semangat Pagi',
    subtitle: 'Lagu ceria buat mulai hari',
    emoji: '☀️',
    query: 'lagu semangat pagi ceria',
    colors: [Color(0xFFFFA726), Color(0xFFEF5350)],
  );
  static const siang = Mood(
    id: 'siang',
    title: 'Fokus Siang',
    subtitle: 'Musik tenang untuk kerja & belajar',
    emoji: '🎯',
    query: 'lofi fokus belajar',
    colors: [Color(0xFF26A69A), Color(0xFF1E88E5)],
  );
  static const sore = Mood(
    id: 'sore',
    title: 'Santai Sore',
    subtitle: 'Akustik hangat sambil ngeteh',
    emoji: '🌇',
    query: 'lagu akustik santai sore',
    colors: [Color(0xFFFF7043), Color(0xFF8E24AA)],
  );
  static const malam = Mood(
    id: 'malam',
    title: 'Malam Santai',
    subtitle: 'Pelan-pelan, lepas penat',
    emoji: '🌙',
    query: 'lagu santai malam indonesia',
    colors: [Color(0xFF3949AB), Color(0xFF00838F)],
  );
  static const larut = Mood(
    id: 'larut',
    title: 'Galau Tengah Malam',
    subtitle: 'Buat yang belum bisa tidur',
    emoji: '💭',
    query: 'lagu galau tengah malam',
    colors: [Color(0xFF283593), Color(0xFF4A148C)],
  );

  static Mood forTime(DateTime t) {
    final h = t.hour;
    if (h >= 5 && h < 10) return pagi;
    if (h >= 10 && h < 15) return siang;
    if (h >= 15 && h < 18) return sore;
    if (h >= 18 && h < 22) return malam;
    return larut;
  }
}
