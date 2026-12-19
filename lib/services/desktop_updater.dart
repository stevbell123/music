import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'update_service.dart';

/// Update otomatis versi PC: unduh ZIP rilis, lalu skrip PowerShell kecil
/// menunggu aplikasi tertutup, mengekstrak, menimpa folder aplikasi, dan
/// membuka ArchiveMusic lagi. Data pengguna ada di %APPDATA%, jadi aman.
class DesktopUpdater {
  DesktopUpdater({String? appDir, String? workDir})
      : appDir = appDir ?? File(Platform.resolvedExecutable).parent.path,
        workDir = workDir ??
            _join(_join(Platform.environment['LOCALAPPDATA'] ?? Directory.systemTemp.path,
                'ArchiveMusic'), 'update');

  static String _join(String a, String b) => '$a${Platform.pathSeparator}$b';

  /// Folder tempat ArchiveMusic.exe berada (ditimpa saat update).
  final String appDir;

  /// Tempat ZIP, hasil ekstrak sementara, skrip, dan log.
  final String workDir;

  String get zipPath => _join(workDir, 'update.zip');
  String get scriptPath => _join(workDir, 'pasang.ps1');
  String get logPath => _join(workDir, 'update.log');

  /// False kalau folder aplikasi tidak bisa ditulis (misalnya di
  /// Program Files): update dibuka di browser seperti dulu.
  Future<bool> canSelfUpdate() async {
    try {
      final probe = File(_join(appDir, '.tes-tulis'));
      await probe.writeAsString('ok', flush: true);
      await probe.delete();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Unduh ZIP rilis. [onProgress] menerima 0..1 (atau null kalau ukuran
  /// tidak diketahui). Ukuran dicek supaya file terpotong tidak dipasang.
  Future<String> download(UpdateInfo update,
      {void Function(double? progress)? onProgress, HttpClient? client}) async {
    await Directory(workDir).create(recursive: true);
    final http = client ?? HttpClient();
    final part = File('$zipPath.part');
    try {
      final request = await http.getUrl(Uri.parse(update.downloadUrl));
      final response = await request.close();
      if (response.statusCode != 200) {
        throw HttpException('Unduhan gagal (HTTP ${response.statusCode})');
      }
      final total = response.contentLength;
      var received = 0;
      final sink = part.openWrite();
      try {
        await for (final chunk in response) {
          sink.add(chunk);
          received += chunk.length;
          onProgress?.call(total > 0 ? received / total : null);
        }
      } finally {
        await sink.close();
      }
      if (total > 0 && received != total) {
        throw const HttpException('Unduhan terputus, coba lagi');
      }
      final zip = File(zipPath);
      if (await zip.exists()) await zip.delete();
      await part.rename(zipPath);
      return zipPath;
    } finally {
      if (client == null) http.close(force: true);
    }
  }

  /// Jalankan skrip pemasang di proses terpisah. Setelah ini aplikasi
  /// harus segera keluar supaya file-nya bisa ditimpa.
  Future<void> launchInstaller({required int appPid, String? exePath}) async {
    await Directory(workDir).create(recursive: true);
    await File(scriptPath).writeAsString(installScript);
    // PowerShell tanpa console (mode detached Dart) tidak mau jalan, jadi
    // lewat `cmd /c start`. Parameter dikirim sebagai -EncodedCommand supaya
    // folder berisi spasi atau & tidak merusak baris perintah.
    await Process.start(
      'cmd.exe',
      [
        '/c', 'start', '""', '/b', 'powershell.exe',
        '-NoProfile',
        '-ExecutionPolicy', 'Bypass',
        '-WindowStyle', 'Hidden',
        '-EncodedCommand',
        encodeCommand(installCommand(
          appPid: appPid,
          exePath: exePath ?? Platform.resolvedExecutable,
        )),
      ],
      mode: ProcessStartMode.detached,
    );
  }

  /// Baris PowerShell yang menjalankan skrip pemasang.
  String installCommand({required int appPid, required String exePath}) {
    String q(String v) => "'${v.replaceAll("'", "''")}'";
    return '& ${q(scriptPath)} -AppPid $appPid -Zip ${q(zipPath)} '
        '-Dest ${q(appDir)} -Exe ${q(exePath)}';
  }

  /// Format -EncodedCommand: base64 dari teks UTF-16LE.
  static String encodeCommand(String command) {
    final bytes = <int>[];
    for (final unit in command.codeUnits) {
      bytes
        ..add(unit & 0xFF)
        ..add(unit >> 8);
    }
    return base64.encode(bytes);
  }

  /// Skrip pemasang. Robocopy diulang karena mesin Java bisa butuh sedetik
  /// untuk berhenti setelah aplikasi tertutup. Apa pun hasilnya, aplikasi
  /// dibuka lagi (kalau gagal, versi lama tetap utuh dan bisa dipakai).
  static const installScript = r'''
param([int]$AppPid, [string]$Zip, [string]$Dest, [string]$Exe)
$ErrorActionPreference = 'Stop'
$work = Split-Path -Parent $Zip
$log = Join-Path $work 'update.log'
$tmp = Join-Path $work 'baru'
try {
  Wait-Process -Id $AppPid -Timeout 60 -ErrorAction SilentlyContinue
  if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force }
  Expand-Archive -LiteralPath $Zip -DestinationPath $tmp -Force
  if (-not (Test-Path -LiteralPath (Join-Path $tmp 'ArchiveMusic.exe'))) { throw 'ZIP tidak berisi ArchiveMusic.exe' }
  $code = 99
  for ($i = 0; $i -lt 20; $i++) {
    robocopy $tmp $Dest /E /R:2 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
    $code = $LASTEXITCODE
    if ($code -lt 8) { break }
    Start-Sleep -Seconds 1
  }
  if ($code -ge 8) { throw "robocopy gagal ($code)" }
  Remove-Item -LiteralPath $tmp -Recurse -Force
  Remove-Item -LiteralPath $Zip -Force
  "OK $(Get-Date -Format s)" | Out-File -LiteralPath $log -Encoding utf8
} catch {
  "GAGAL $(Get-Date -Format s): $_" | Out-File -LiteralPath $log -Encoding utf8
}
Start-Process -FilePath $Exe
''';
}
