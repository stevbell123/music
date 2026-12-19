import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../models/song.dart';

/// Ekstensi audio yang bisa diputar libmpv versi PC.
const localAudioExtensions = {
  'mp3', 'm4a', 'aac', 'flac', 'wav', 'ogg', 'opus', 'oga', 'wma', 'webm', 'mka', 'aiff',
};

/// Batas lagu sekali seret, supaya folder besar tidak membuat aplikasi berat.
const maxLocalSongs = 1000;

bool isLocalAudioFile(String path) {
  final dot = path.lastIndexOf('.');
  if (dot == -1) return false;
  return localAudioExtensions.contains(path.substring(dot + 1).toLowerCase());
}

/// File dan isi folder (beserta subfolder) yang diseret, urut per folder.
Future<List<Song>> collectLocalSongs(List<String> paths) async {
  final files = <String>[];
  for (final path in paths) {
    if (files.length >= maxLocalSongs) break;
    if (await FileSystemEntity.isDirectory(path)) {
      final found = <String>[];
      try {
        await for (final e in Directory(path).list(recursive: true, followLinks: false)) {
          if (e is File && isLocalAudioFile(e.path)) found.add(e.path);
          if (found.length >= maxLocalSongs) break;
        }
      } on FileSystemException {
        // Folder tanpa izin baca: ambil yang sempat terbaca.
      }
      found.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      files.addAll(found);
    } else if (isLocalAudioFile(path) && await File(path).exists()) {
      files.add(path);
    }
  }
  final songs = <Song>[];
  for (final path in files.take(maxLocalSongs)) {
    songs.add(await localSongFromFile(path));
  }
  return songs;
}

/// Lagu dari file: judul/artis dari tag ID3 (MP3), kalau tidak ada dari
/// nama file "Artis - Judul".
Future<Song> localSongFromFile(String path) async {
  Id3Tags? tags;
  if (path.toLowerCase().endsWith('.mp3')) {
    try {
      tags = await readId3Tags(File(path));
    } catch (_) {}
  }
  final fromName = songNameFromPath(path);
  final title = tags?.title?.trim();
  final artist = tags?.artist?.trim();
  return Song(
    videoId: '${Song.localPrefix}$path',
    title: title == null || title.isEmpty ? fromName.$1 : title,
    artist: artist == null || artist.isEmpty ? fromName.$2 : artist,
  );
}

/// (judul, artis) dari nama file. "01 - Artis - Judul.mp3" -> (Judul, Artis).
(String, String) songNameFromPath(String path) {
  var name = path.split(RegExp(r'[\\/]')).last;
  final dot = name.lastIndexOf('.');
  if (dot > 0) name = name.substring(0, dot);
  name = name.replaceAll('_', ' ').trim();
  // Nomor trek di depan: "01 ", "01. ", "01 - ".
  name = name.replaceFirst(RegExp(r'^\d{1,3}\s*(?:[.\-]\s*)?(?=\D)'), '').trim();
  final parts = name.split(RegExp(r'\s+-\s+'));
  if (parts.length >= 2 && parts.first.isNotEmpty) {
    return (parts.sublist(1).join(' - '), parts.first);
  }
  return (name.isEmpty ? 'Tanpa judul' : name, Song.localArtist);
}

class Id3Tags {
  final String? title;
  final String? artist;
  const Id3Tags({this.title, this.artist});
}

/// Membaca TIT2 (judul) dan TPE1 (artis) dari tag ID3v2.3/2.4 di awal MP3.
Future<Id3Tags?> readId3Tags(File file) async {
  final raf = await file.open();
  try {
    final header = await raf.read(10);
    if (header.length < 10 || ascii.decode(header.sublist(0, 3), allowInvalid: true) != 'ID3') {
      return null;
    }
    final version = header[3];
    if (version < 3 || version > 4) return null;
    final size = _synchsafe(header, 6);
    final body = await raf.read(size.clamp(0, 512 * 1024));
    return parseId3Frames(body, version);
  } finally {
    await raf.close();
  }
}

Id3Tags parseId3Frames(Uint8List body, int version) {
  String? title;
  String? artist;
  var i = 0;
  while (i + 10 <= body.length && (title == null || artist == null)) {
    final id = String.fromCharCodes(body.sublist(i, i + 4));
    if (!RegExp(r'^[A-Z0-9]{4}$').hasMatch(id)) break; // padding
    final size = version == 4
        ? _synchsafe(body, i + 4)
        : (body[i + 4] << 24) | (body[i + 5] << 16) | (body[i + 6] << 8) | body[i + 7];
    final start = i + 10;
    final end = start + size;
    if (size <= 0 || end > body.length) break;
    if (id == 'TIT2' || id == 'TPE1') {
      final text = _decodeText(body.sublist(start, end));
      if (id == 'TIT2') title = text;
      if (id == 'TPE1') artist = text;
    }
    i = end;
  }
  return Id3Tags(title: title, artist: artist);
}

int _synchsafe(List<int> b, int o) =>
    (b[o] & 0x7f) << 21 | (b[o + 1] & 0x7f) << 14 | (b[o + 2] & 0x7f) << 7 | (b[o + 3] & 0x7f);

String? _decodeText(Uint8List data) {
  if (data.isEmpty) return null;
  final enc = data[0];
  var bytes = data.sublist(1);
  String text;
  switch (enc) {
    case 1: // UTF-16 dengan BOM
    case 2: // UTF-16BE
      var bigEndian = enc == 2;
      if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
        bigEndian = false;
        bytes = bytes.sublist(2);
      } else if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
        bigEndian = true;
        bytes = bytes.sublist(2);
      }
      final units = <int>[];
      for (var k = 0; k + 1 < bytes.length; k += 2) {
        units.add(bigEndian ? (bytes[k] << 8) | bytes[k + 1] : bytes[k] | (bytes[k + 1] << 8));
      }
      text = String.fromCharCodes(units);
    case 3:
      text = utf8.decode(bytes, allowMalformed: true);
    default:
      text = latin1.decode(bytes);
  }
  // Beberapa artis dipisah \0 (ID3v2.4); ambil yang pertama.
  final cut = text.indexOf('\u0000');
  final value = (cut == -1 ? text : text.substring(0, cut)).trim();
  return value.isEmpty ? null : value;
}
