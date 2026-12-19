import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/song.dart';

/// HP <-> PC lewat Wi-Fi yang sama, tanpa server luar:
/// - PC menjalankan server HTTP kecil (hanya kalau "Hubungkan HP" dinyalakan).
/// - HP memindai QR di PC (kamera biasa membuka halaman PC, lalu tombol di
///   halaman itu membuka ArchiveMusic), atau mengetik alamat + kode.
/// - Sinkron: HP mengirim koleksinya, PC menggabungkan lalu mengirim balik
///   hasil gabungan, HP ikut menggabungkan. Tidak ada yang terhapus.
/// - Remote: HP membaca status lagu di PC dan mengirim perintah.
const pcLinkDefaultPort = 47300;
const pcLinkKeyHeader = 'x-archivemusic-key';

/// Huruf tanpa yang mirip (0/O, 1/I/L) supaya mudah diketik dari layar PC.
const _codeAlphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

String newPairCode([Random? random]) {
  final r = random ?? Random.secure();
  return List.generate(8, (_) => _codeAlphabet[r.nextInt(_codeAlphabet.length)]).join();
}

/// "K7QM2ZXP" -> "K7QM-2ZXP" untuk ditampilkan.
String formatPairCode(String code) =>
    code.length == 8 ? '${code.substring(0, 4)}-${code.substring(4)}' : code;

/// Ketikan pengguna -> kode baku (huruf besar, tanpa spasi/strip).
String normalizePairCode(String input) =>
    input.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

/// Status lagu di PC untuk layar remote di HP.
class RemoteState {
  const RemoteState({
    this.title,
    this.artist,
    this.artUrl,
    this.playing = false,
    this.loading = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.favorite = false,
    this.hasNext = false,
  });

  final String? title;
  final String? artist;
  final String? artUrl;
  final bool playing;
  final bool loading;
  final Duration position;
  final Duration duration;
  final bool favorite;
  final bool hasNext;

  bool get hasSong => title != null;

  Map<String, dynamic> toJson() => {
        if (title != null) 'title': title,
        if (artist != null) 'artist': artist,
        if (artUrl != null) 'art': artUrl,
        'playing': playing,
        'loading': loading,
        'pos': position.inMilliseconds,
        'dur': duration.inMilliseconds,
        'fav': favorite,
        'next': hasNext,
      };

  factory RemoteState.fromJson(Map<String, dynamic> j) => RemoteState(
        title: j['title'] as String?,
        artist: j['artist'] as String?,
        artUrl: j['art'] as String?,
        playing: j['playing'] == true,
        loading: j['loading'] == true,
        position: Duration(milliseconds: (j['pos'] as num?)?.toInt() ?? 0),
        duration: Duration(milliseconds: (j['dur'] as num?)?.toInt() ?? 0),
        favorite: j['fav'] == true,
        hasNext: j['next'] == true,
      );
}

/// Yang dibutuhkan server dari aplikasi PC (diisi PlayerController).
abstract class LinkHost {
  /// Koleksi (format cadangan) tanpa lagu dari file lokal.
  String exportLibrary();

  /// Gabungkan koleksi dari HP, lalu kembalikan koleksi hasil gabungan.
  Future<String> mergeLibrary(String json);

  RemoteState remoteState();

  /// toggle, next, previous, seek {ms}, favorite, play {song}.
  Future<void> remoteCommand(String command, Map<String, dynamic> args);
}

// ======================================================================
// PC: server
// ======================================================================

class PcLinkServer {
  PcLinkServer({required this.host, required this.code, this.deviceName = 'PC'});

  final LinkHost host;
  final String deviceName;
  String code;

  HttpServer? _server;
  final _failures = <DateTime>[];

  /// Kapan & dari mana sinkron terakhir (untuk ditampilkan di PC).
  final ValueNotifier<String?> lastSync = ValueNotifier(null);

  int? get port => _server?.port;
  bool get running => _server != null;

  Future<void> start({int port = pcLinkDefaultPort, Object? address}) async {
    if (_server != null) return;
    final bind = address ?? InternetAddress.anyIPv4;
    try {
      _server = await HttpServer.bind(bind, port);
    } on SocketException {
      _server = await HttpServer.bind(bind, 0); // port dipakai aplikasi lain
    }
    _server!.listen((req) => unawaited(_handle(req)), onError: (_) {});
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
  }

  /// Kode salah lebih dari 20x dalam semenit: tolak sementara.
  bool _blocked() {
    final now = DateTime.now();
    _failures.removeWhere((t) => now.difference(t) > const Duration(minutes: 1));
    return _failures.length >= 20;
  }

  bool _authorized(HttpRequest req) {
    final given = req.headers.value(pcLinkKeyHeader) ?? req.uri.queryParameters['k'] ?? '';
    final ok = _sameCode(normalizePairCode(given), code);
    if (!ok) _failures.add(DateTime.now());
    return ok;
  }

  static bool _sameCode(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  Future<void> _handle(HttpRequest req) async {
    final res = req.response;
    try {
      if (_blocked()) return _send(res, 429, {'error': 'Terlalu banyak percobaan'});
      if (!_authorized(req)) return _send(res, 401, {'error': 'Kode salah'});
      switch ((req.method, req.uri.path)) {
        case ('GET', '/hubungkan'):
          return _pairPage(req);
        case ('GET', '/api/info'):
          return _send(res, 200, {'app': 'ArchiveMusic', 'name': deviceName});
        case ('POST', '/api/sync'):
          final body = await _body(req);
          final merged = await host.mergeLibrary(body);
          final from = req.headers.value('x-archivemusic-device') ?? 'HP';
          lastSync.value = '$from · ${_clock(DateTime.now())}';
          res.headers.contentType = ContentType.json;
          res.write(merged);
          return res.close();
        case ('GET', '/api/state'):
          return _send(res, 200, host.remoteState().toJson());
        case ('POST', '/api/cmd'):
          final json = jsonDecode(await _body(req)) as Map<String, dynamic>;
          await host.remoteCommand(json['cmd'] as String? ?? '', json);
          return _send(res, 200, host.remoteState().toJson());
        default:
          return _send(res, 404, {'error': 'Tidak ada'});
      }
    } catch (e) {
      try {
        await _send(res, 500, {'error': '$e'});
      } catch (_) {}
    }
  }

  static String _clock(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}.${t.minute.toString().padLeft(2, '0')}';

  static Future<String> _body(HttpRequest req) async {
    final bytes = <int>[];
    await for (final chunk in req) {
      bytes.addAll(chunk);
      if (bytes.length > 16 * 1024 * 1024) throw const FormatException('Data terlalu besar');
    }
    return utf8.decode(bytes);
  }

  static Future<void> _send(HttpResponse res, int status, Object json) {
    res.statusCode = status;
    res.headers.contentType = ContentType.json;
    res.write(jsonEncode(json));
    return res.close();
  }

  /// Halaman yang dibuka kamera HP dari QR: tombol ke aplikasi.
  Future<void> _pairPage(HttpRequest req) {
    final hostHeader = req.headers.host ?? '';
    final port = req.headers.port ?? this.port ?? pcLinkDefaultPort;
    final link = Uri(scheme: 'archivemusic', host: 'pair', queryParameters: {
      'h': hostHeader,
      'p': '$port',
      'k': code,
      'n': deviceName,
    }).toString();
    const esc = HtmlEscape(HtmlEscapeMode.attribute);
    final res = req.response
      ..statusCode = 200
      ..headers.contentType = ContentType.html;
    res.write('''<!DOCTYPE html><html lang="id"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Hubungkan ke ArchiveMusic</title>
<style>body{background:#0A0A0A;color:#fff;font-family:sans-serif;text-align:center;padding:48px 24px}
a.b{display:inline-block;background:#00E5FF;color:#000;padding:16px 28px;border-radius:999px;
font-weight:bold;text-decoration:none;font-size:18px;margin:24px 0}p{color:#aaa;line-height:1.5}</style>
</head><body><h2>Hubungkan HP ke ${esc.convert(deviceName)}</h2>
<a class="b" href="${esc.convert(link)}">Buka di ArchiveMusic</a>
<p>Kalau tombol tidak membuka aplikasi: buka ArchiveMusic di HP, Pengaturan,
Sambungkan ke PC, lalu ketik alamat <b>${esc.convert(hostHeader)}:$port</b>
dan kode <b>${formatPairCode(code)}</b>.</p></body></html>''');
    return res.close();
  }
}

/// Alamat IPv4 PC di jaringan lokal, yang paling mungkin dipakai HP dulu
/// (Wi-Fi/Ethernet; adaptor virtual seperti Hyper-V/VirtualBox di belakang).
Future<List<String>> localIpv4Addresses() async {
  final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
  int rank(NetworkInterface i) {
    final n = i.name.toLowerCase();
    if (RegExp(r'vethernet|virtual|vmware|hyper-v|vbox|docker|wsl|loopback|bluetooth|tailscale|zerotier')
        .hasMatch(n)) {
      return 2;
    }
    if (n.contains('wi-fi') || n.contains('wifi') || n.contains('wlan') || n.contains('wireless')) {
      return 0;
    }
    return 1;
  }

  bool private(String a) =>
      a.startsWith('192.168.') ||
      a.startsWith('10.') ||
      RegExp(r'^172\.(1[6-9]|2\d|3[01])\.').hasMatch(a);

  final sorted = [...interfaces]..sort((a, b) => rank(a).compareTo(rank(b)));
  return [
    for (final i in sorted)
      for (final a in i.addresses)
        if (!a.isLoopback && private(a.address)) a.address,
  ];
}

// ======================================================================
// HP: klien
// ======================================================================

class PcPairing {
  const PcPairing({required this.host, required this.port, required this.code, this.name = 'PC'});

  final String host;
  final int port;
  final String code;
  final String name;

  Map<String, dynamic> toJson() => {'h': host, 'p': port, 'k': code, 'n': name};

  factory PcPairing.fromJson(Map<String, dynamic> j) => PcPairing(
        host: j['h'] as String,
        port: (j['p'] as num).toInt(),
        code: j['k'] as String,
        name: j['n'] as String? ?? 'PC',
      );

  /// Dari tautan `archivemusic://pair?h=..&p=..&k=..&n=..` (halaman QR).
  static PcPairing? fromUri(Uri uri) {
    final q = uri.queryParameters;
    var host = q['h'] ?? '';
    // Header Host bisa berisi port juga ("192.168.1.5:47300").
    if (host.contains(':')) host = host.substring(0, host.indexOf(':'));
    final port = int.tryParse(q['p'] ?? '');
    final code = normalizePairCode(q['k'] ?? '');
    if (host.isEmpty || port == null || code.length != 8) return null;
    return PcPairing(host: host, port: port, code: code, name: q['n'] ?? 'PC');
  }

  /// Dari ketikan manual: alamat "192.168.1.5:47300" (port boleh kosong).
  static PcPairing? fromInput(String address, String code) {
    final a = address.trim().replaceFirst(RegExp(r'^https?://'), '');
    final parts = a.split(':');
    final host = parts.first.trim();
    final port = parts.length > 1 ? int.tryParse(parts[1].replaceAll(RegExp(r'\D'), '')) : null;
    final c = normalizePairCode(code);
    if (host.isEmpty || c.length != 8) return null;
    return PcPairing(host: host, port: port ?? pcLinkDefaultPort, code: c);
  }
}

class PcLinkException implements Exception {
  PcLinkException(this.message);
  final String message;
  @override
  String toString() => message;
}

class PcLinkClient {
  PcLinkClient(this.pairing, {HttpClient? client, this.deviceName = 'HP'})
      : _http = client ?? (HttpClient()..connectionTimeout = const Duration(seconds: 4));

  final PcPairing pairing;
  final String deviceName;
  final HttpClient _http;

  Uri _uri(String path) => Uri(scheme: 'http', host: pairing.host, port: pairing.port, path: path);

  Future<String> _request(String method, String path,
      {String? body, Duration timeout = const Duration(seconds: 8)}) async {
    try {
      final req = await _http.openUrl(method, _uri(path)).timeout(timeout);
      req.headers.set(pcLinkKeyHeader, pairing.code);
      req.headers.set('x-archivemusic-device', deviceName);
      if (body != null) {
        req.headers.contentType = ContentType.json;
        req.add(utf8.encode(body));
      }
      final res = await req.close().timeout(timeout);
      final text = await utf8.decodeStream(res).timeout(timeout);
      if (res.statusCode == 401) throw PcLinkException('Kode salah. Pindai QR lagi di PC.');
      if (res.statusCode == 429) throw PcLinkException('Terlalu banyak percobaan, tunggu sebentar.');
      if (res.statusCode != 200) throw PcLinkException('PC menjawab ${res.statusCode}');
      return text;
    } on PcLinkException {
      rethrow;
    } on TimeoutException {
      throw PcLinkException('PC tidak menjawab. Pastikan ArchiveMusic di PC terbuka, '
          '"Hubungkan HP" nyala, dan HP di Wi-Fi yang sama.');
    } on SocketException {
      throw PcLinkException('PC tidak ditemukan di ${pairing.host}:${pairing.port}. '
          'Pastikan HP dan PC di Wi-Fi yang sama.');
    }
  }

  /// Nama PC; sekaligus memastikan alamat & kode benar.
  Future<String> info() async {
    final json = jsonDecode(await _request('GET', '/api/info')) as Map<String, dynamic>;
    if (json['app'] != 'ArchiveMusic') throw PcLinkException('Itu bukan ArchiveMusic');
    return json['name'] as String? ?? 'PC';
  }

  /// Kirim koleksi HP, terima koleksi gabungan dari PC.
  Future<String> sync(String libraryJson) =>
      _request('POST', '/api/sync', body: libraryJson, timeout: const Duration(seconds: 30));

  Future<RemoteState> state() async =>
      RemoteState.fromJson(jsonDecode(await _request('GET', '/api/state')) as Map<String, dynamic>);

  Future<RemoteState> command(String cmd, [Map<String, dynamic> args = const {}]) async =>
      RemoteState.fromJson(jsonDecode(await _request('POST', '/api/cmd',
          body: jsonEncode({...args, 'cmd': cmd}))) as Map<String, dynamic>);

  Future<RemoteState> playOnPc(Song song) => command('play', {'song': song.toJson()});

  void close() => _http.close(force: true);
}

/// Pasangan PC yang tersimpan di HP.
class PcPairingStore {
  static const _key = 'pc_link_pairing_v1';

  Future<PcPairing?> load() async {
    final raw = (await SharedPreferences.getInstance()).getString(_key);
    if (raw == null) return null;
    try {
      return PcPairing.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> save(PcPairing? pairing) async {
    final prefs = await SharedPreferences.getInstance();
    if (pairing == null) {
      await prefs.remove(_key);
    } else {
      await prefs.setString(_key, jsonEncode(pairing.toJson()));
    }
  }
}
