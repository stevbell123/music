import 'failure.dart';
import 'result.dart';

class PermissionService {
  Future<Result<bool>> requestAudioPermission() async {
    // sementara: bypass agar app bisa build & jalan dulu
    return Result.success(true);
  }
}