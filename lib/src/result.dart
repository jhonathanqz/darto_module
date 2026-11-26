import 'dart:async';

import 'error_api.dart';

/// The outcome of an operation that can either succeed with a value of type
/// [T] ([Success]) or fail with a message and an optional error ([Failure]).
///
/// `Result` is a sealed class, so it works with exhaustive pattern matching:
///
/// ```dart
/// final result = await getUser(id);
/// switch (result) {
///   case Success(:final data):
///     print('Hello ${data.name}');
///   case Failure(:final message, :final error):
///     print('Failed: $message ($error)');
/// }
/// ```
///
/// or with the functional helpers [when], [fold], [map], [flatMap],
/// [getOrNull], [getOrElse] and [getOrThrow].
sealed class Result<T> {
  const Result._();

  /// Creates a [Success] when neither [errorMessage] nor [exception] is set,
  /// and a [Failure] otherwise. Kept for compatibility with 0.0.1.
  ///
  /// Throws an [ArgumentError] when it would create a [Success] but [data] is
  /// not a [T] (e.g. `null` for a non-nullable [T]).
  @Deprecated('Use Result.success or Result.failure. '
      'Will be removed in 1.0.0.')
  factory Result({
    required T? data,
    String? errorMessage,
    Map<String, String>? params,
    Exception? exception,
  }) {
    if (errorMessage != null || exception != null) {
      return Failure<T>(
        errorMessage ?? exception.toString(),
        error: exception,
        params: params,
      );
    }
    if (data is T) return Success<T>(data);
    throw ArgumentError.value(data, 'data', 'must be a $T for a success');
  }

  /// Creates a successful result holding [data].
  const factory Result.success(T data) = Success<T>;

  /// Creates a failed result.
  ///
  /// * [errorMessage] — a client-facing description of the failure.
  /// * [params] — optional extra key/value information.
  /// * [error] — the underlying error/exception, if any. When it is an
  ///   `ErrorApi`, `ResultHandler.fromResult` uses its HTTP status.
  /// * [stackTrace] — where [error] was thrown.
  const factory Result.failure(
    String errorMessage, [
    Map<String, String>? params,
    Object? error,
    StackTrace? stackTrace,
  ]) = Failure<T>._positional;

  /// Creates a failed result from a caught [error].
  ///
  /// [message] defaults to [ErrorApi.message] when [error] is an [ErrorApi],
  /// and to `error.toString()` otherwise.
  factory Result.fromError(
    Object error, {
    String? message,
    StackTrace? stackTrace,
    Map<String, String>? params,
  }) =>
      Failure<T>(
        message ?? _messageOf(error),
        error: error,
        stackTrace: stackTrace,
        params: params,
      );

  /// Runs [body] and wraps its value in a [Success], or any thrown error in a
  /// [Failure] (with its stack trace).
  ///
  /// ```dart
  /// final result = await Result.guard(() => repository.findById(id));
  /// ```
  static Future<Result<T>> guard<T>(
    FutureOr<T> Function() body, {
    String? message,
  }) async {
    try {
      return Success<T>(await body());
    } catch (error, stackTrace) {
      return Result<T>.fromError(
        error,
        message: message,
        stackTrace: stackTrace,
      );
    }
  }

  /// Whether this is a [Success].
  bool get isSuccess => this is Success<T>;

  /// Whether this is a [Failure].
  bool get isFailure => this is Failure<T>;

  /// Same as [isFailure]. Kept for compatibility with 0.0.1.
  bool get isError => isFailure;

  /// The value of a [Success], or `null` for a [Failure].
  T? get data;

  /// The message of a [Failure], or `null` for a [Success].
  String? get errorMessage;

  /// The extra parameters of a [Failure], or `null`.
  Map<String, String>? get params;

  /// The error of a [Failure], or `null`.
  Object? get error;

  /// The stack trace of a [Failure]'s [error], or `null`.
  StackTrace? get stackTrace;

  /// The [error] of a [Failure] when it is an [Exception], otherwise `null`.
  /// Kept for compatibility with 0.0.1; prefer [error].
  Exception? get exception {
    final e = error;
    return e is Exception ? e : null;
  }

  /// Calls [success] or [failure] depending on the variant and returns its
  /// result.
  R when<R>({
    required R Function(T data) success,
    required R Function(Failure<T> failure) failure,
  }) =>
      switch (this) {
        Success<T>(:final data) => success(data),
        final Failure<T> f => failure(f),
      };

  /// Positional variant of [when].
  R fold<R>(
    R Function(T data) onSuccess,
    R Function(Failure<T> failure) onFailure,
  ) =>
      when(success: onSuccess, failure: onFailure);

  /// Transforms the value of a [Success]; a [Failure] is passed through.
  Result<R> map<R>(R Function(T data) transform) => switch (this) {
        Success<T>(:final data) => Success<R>(transform(data)),
        final Failure<T> f => f.cast<R>(),
      };

  /// Chains another result-returning operation on a [Success]; a [Failure]
  /// is passed through.
  Result<R> flatMap<R>(Result<R> Function(T data) transform) => switch (this) {
        Success<T>(:final data) => transform(data),
        final Failure<T> f => f.cast<R>(),
      };

  /// The value of a [Success], or `null` for a [Failure].
  T? getOrNull() => data;

  /// The value of a [Success], or the value returned by [orElse].
  T getOrElse(T Function(Failure<T> failure) orElse) => switch (this) {
        Success<T>(:final data) => data,
        final Failure<T> f => orElse(f),
      };

  /// The value of a [Success]; for a [Failure], rethrows its [error] (with
  /// its original stack trace when available) or throws a [StateError] when
  /// there is no error object.
  T getOrThrow() {
    switch (this) {
      case Success<T>(:final data):
        return data;
      case Failure<T>(:final message, :final error, :final stackTrace):
        if (error == null) throw StateError(message);
        if (stackTrace != null) Error.throwWithStackTrace(error, stackTrace);
        throw error;
    }
  }

  static String _messageOf(Object error) =>
      error is ErrorApi ? error.message : error.toString();
}

/// A successful [Result] holding [data].
final class Success<T> extends Result<T> {
  /// Creates a successful result holding [data].
  const Success(this.data) : super._();

  @override
  final T data;

  @override
  String? get errorMessage => null;

  @override
  Map<String, String>? get params => null;

  @override
  Object? get error => null;

  @override
  StackTrace? get stackTrace => null;

  @override
  bool operator ==(Object other) => other is Success<T> && other.data == data;

  @override
  int get hashCode => Object.hash(Success, data);

  @override
  String toString() => 'Success<$T>($data)';
}

/// A failed [Result].
final class Failure<T> extends Result<T> {
  /// Creates a failed result with a client-facing [message].
  const Failure(
    this.message, {
    this.error,
    this.stackTrace,
    this.params,
  }) : super._();

  const Failure._positional(
    this.message, [
    this.params,
    this.error,
    this.stackTrace,
  ]) : super._();

  /// Client-facing description of the failure.
  final String message;

  @override
  final Object? error;

  @override
  final StackTrace? stackTrace;

  @override
  final Map<String, String>? params;

  @override
  T? get data => null;

  @override
  String get errorMessage => message;

  /// Returns this failure typed as a `Failure<R>` (failures carry no value,
  /// so this is always safe).
  Failure<R> cast<R>() => Failure<R>(
        message,
        error: error,
        stackTrace: stackTrace,
        params: params,
      );

  @override
  bool operator ==(Object other) =>
      other is Failure<T> && other.message == message && other.error == error;

  @override
  int get hashCode => Object.hash(Failure, message, error);

  @override
  String toString() =>
      'Failure<$T>($message${error == null ? '' : ', error: $error'})';
}
