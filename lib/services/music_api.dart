import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';

/// Hasil dari endpoint `/search_and_play`.
class StreamResult {
  final String title;
  final String artist;
  final String streamUrl;
  final Map<String, String> headers;

  const StreamResult({
    required this.title,
    required this.artist,
    required this.streamUrl,
    required this.headers,
  });
}

class MusicApiException implements Exception {
  final String message;
  const MusicApiException(this.message);
  @override
  String toString() => message;
}

/// Klien untuk backend FastAPI.
class MusicApi {
  final http.Client _client;
  MusicApi({http.Client? client}) : _client = client ?? http.Client();

  Uri _uri(String path, Map<String, String> params) =>
      Uri.parse('${AppConfig.serverUrl}$path').replace(queryParameters: params);

  Future<StreamResult> searchAndPlay(String query) async {
    final http.Response response;
    try {
      response = await _client
          .get(_uri('/search_and_play', {'query': query}),
              headers: AppConfig.serverHeaders)
          .timeout(const Duration(seconds: 90));
    } catch (e) {
      throw MusicApiException('Gagal terhubung ke server: $e');
    }

    if (response.statusCode != 200) {
      throw MusicApiException('Server error (kode ${response.statusCode})');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (data['status'] != 'success') {
      throw MusicApiException('Gagal dari server: ${data['message']}');
    }

    return StreamResult(
      title: data['title'] as String? ?? query,
      artist: data['artist'] as String? ?? 'Unknown',
      streamUrl: data['stream_url'] as String,
      headers: Map<String, String>.from(data['headers'] ?? const {}),
    );
  }

  /// Lirik dari server sendiri. Mengembalikan null kalau tidak ada.
  Future<String?> lyrics(String query) async {
    try {
      final response = await _client
          .get(_uri('/lyrics', {'query': query}),
              headers: AppConfig.serverHeaders)
          .timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['status'] == 'success' && data['lyrics'] != null) {
          return data['lyrics'] as String;
        }
      }
    } catch (_) {}
    return null;
  }
}
