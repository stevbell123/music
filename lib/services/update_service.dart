import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import '../config/app_config.dart';
import 'youtube_source.dart';

class UpdateInfo {
  final String version;
  final int buildNumber;
  final String downloadUrl;
  final String notes;

  const UpdateInfo({
    required this.version,
    required this.buildNumber,
    required this.downloadUrl,
    required this.notes,
  });
}

/// Cek GitHub Releases. Setiap push ke main, GitHub Actions membuat
/// rilis `v1.0.<nomor build>` berisi APK (HP) dan `-windows.zip` (PC).
/// Kalau nomor build di rilis lebih besar dari aplikasi yang terpasang,
/// berarti ada update.
class UpdateService {
  Future<int> currentBuildNumber() async {
    final info = await PackageInfo.fromPlatform();
    return int.tryParse(info.buildNumber) ?? 0;
  }

  Future<String> currentVersion() async {
    final info = await PackageInfo.fromPlatform();
    return '${info.version} (${info.buildNumber})';
  }

  /// Null kalau tidak ada update atau gagal cek.
  Future<UpdateInfo?> check() async {
    try {
      final response = await http.get(
        Uri.parse(
            'https://api.github.com/repos/${AppConfig.githubRepo}/releases/latest'),
        headers: {'Accept': 'application/vnd.github+json'},
      ).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return null;

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final tag = data['tag_name'] as String? ?? '';
      final build = int.tryParse(tag.split('.').last) ?? 0;
      if (build <= await currentBuildNumber()) return null;

      final assets = (data['assets'] as List?) ?? const [];
      final suffix = YoutubeSource.isWindows ? '-windows.zip' : '.apk';
      final file = assets.cast<Map<String, dynamic>>().firstWhere(
            (a) => (a['name'] as String? ?? '').endsWith(suffix),
            orElse: () => const {},
          );
      final url = file['browser_download_url'] as String?;
      if (url == null) return null;

      return UpdateInfo(
        version: tag,
        buildNumber: build,
        downloadUrl: url,
        notes: data['body'] as String? ?? '',
      );
    } catch (_) {
      return null;
    }
  }
}
