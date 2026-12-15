/// Konfigurasi aplikasi. Tidak ada server dan tidak ada secret:
/// lagu diambil langsung dari HP lewat NewPipeExtractor.
class AppConfig {
  AppConfig._();

  /// Repo GitHub tempat APK dirilis. Dipakai untuk cek update.
  static const String githubRepo = 'stevbell123/music';
}
