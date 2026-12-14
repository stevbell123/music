/// Konfigurasi aplikasi yang dibaca saat build lewat `--dart-define`.
///
/// Contoh:
/// ```
/// flutter run --dart-define=SERVER_URL=https://nama-space.hf.space
/// ```
///
/// Tidak ada secret yang disimpan di repo. Kalau server lama masih
/// mengecek header `X-API-KEY`, isi sementara lewat
/// `--dart-define=API_KEY=...` (jangan di-commit).
class AppConfig {
  AppConfig._();

  static const String serverUrl = String.fromEnvironment(
    'SERVER_URL',
    defaultValue: 'https://superstev-music.hf.space',
  );

  static const String _apiKey = String.fromEnvironment('API_KEY');

  /// Header untuk request ke backend sendiri.
  static Map<String, String> get serverHeaders =>
      _apiKey.isEmpty ? const {} : {'X-API-KEY': _apiKey};
}
