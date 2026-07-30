import 'failure.dart';

class Result<T> {
  final T? data;
  final Failure? failure;

  const Result._({this.data, this.failure});

  bool get isSuccess => data != null && failure == null;
  bool get isFailure => failure != null;

  factory Result.success(T data) => Result._(data: data);
  factory Result.error(Failure failure) => Result._(failure: failure);
}