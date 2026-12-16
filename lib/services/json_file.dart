import 'dart:convert';
import 'dart:io';

/// File JSON kecil yang ditulis dengan aman: tulis ke file sementara dulu
/// baru diganti, jadi tidak rusak kalau aplikasi mati di tengah jalan.
class JsonFile {
  JsonFile(String path) : _file = File(path);

  final File _file;
  Future<void> _last = Future.value();

  Future<Map<String, dynamic>?> read() async {
    try {
      return Map<String, dynamic>.from(jsonDecode(await _file.readAsString()) as Map);
    } catch (_) {
      return null;
    }
  }

  /// Penulisan diantre supaya yang terakhir selalu menang.
  Future<void> write(Map<String, dynamic> data) {
    final text = jsonEncode(data);
    return _last = _last.then((_) async {
      try {
        final temp = File('${_file.path}.tmp');
        await temp.writeAsString(text, flush: true);
        await temp.rename(_file.path);
      } catch (_) {}
    });
  }
}
