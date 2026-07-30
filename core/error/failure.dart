abstract class Failure {
  final String message;
  const Failure(this.message);
}

class PermissionFailure extends Failure {
  const PermissionFailure([super.message = 'Storage permission denied']);
}

class DataFailure extends Failure {
  const DataFailure([super.message = 'Failed to fetch data']);
}

class UnknownFailure extends Failure {
  const UnknownFailure([super.message = 'Unknown error occurred']);
}