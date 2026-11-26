// ignore_for_file: deprecated_member_use_from_same_package

import 'package:darto_module/darto_module.dart';
import 'package:test/test.dart';

void main() {
  group('Result.success', () {
    const Result<int> result = Result.success(42);

    test('exposes the data', () {
      expect(result, isA<Success<int>>());
      expect(result.isSuccess, isTrue);
      expect(result.isFailure, isFalse);
      expect(result.isError, isFalse);
      expect(result.data, 42);
      expect(result.errorMessage, isNull);
      expect(result.error, isNull);
      expect(result.exception, isNull);
      expect(result.stackTrace, isNull);
      expect(result.params, isNull);
    });

    test('functional helpers', () {
      expect(
          result.when(success: (d) => 'ok $d', failure: (_) => 'ko'), 'ok 42');
      expect(result.fold((d) => d * 2, (_) => -1), 84);
      expect(result.map((d) => '$d'), const Result<String>.success('42'));
      expect(
        result.flatMap((d) => const Result<String>.failure('nope')).isFailure,
        isTrue,
      );
      expect(result.getOrNull(), 42);
      expect(result.getOrElse((_) => 0), 42);
      expect(result.getOrThrow(), 42);
    });

    test('supports nullable types', () {
      const Result<String?> nullable = Result.success(null);
      expect(nullable.isSuccess, isTrue);
      expect(nullable.data, isNull);
    });

    test('equality', () {
      expect(const Result.success(1), const Result.success(1));
      expect(const Result.success(1), isNot(const Result.success(2)));
    });
  });

  group('Result.failure', () {
    final error = NotFoundApi('missing');
    final stack = StackTrace.current;
    final Result<int> result =
        Result.failure('Not here', {'id': '1'}, error, stack);

    test('exposes message, params, error and stack trace', () {
      expect(result, isA<Failure<int>>());
      expect(result.isFailure, isTrue);
      expect(result.isError, isTrue);
      expect(result.data, isNull);
      expect(result.errorMessage, 'Not here');
      expect(result.params, {'id': '1'});
      expect(result.error, same(error));
      expect(result.exception, same(error));
      expect(result.stackTrace, same(stack));
    });

    test('exception is null for non-Exception errors', () {
      final r = Result<int>.failure('x', null, StateError('boom'));
      expect(r.error, isA<StateError>());
      expect(r.exception, isNull);
    });

    test('functional helpers', () {
      expect(
        result.when(success: (_) => 'ok', failure: (f) => f.message),
        'Not here',
      );
      expect(result.fold((_) => 1, (_) => -1), -1);
      final mapped = result.map((d) => '$d');
      expect(mapped, isA<Failure<String>>());
      expect(mapped.errorMessage, 'Not here');
      expect(mapped.error, same(error));
      expect(result.flatMap((d) => Result.success('$d')).isFailure, isTrue);
      expect(result.getOrNull(), isNull);
      expect(result.getOrElse((f) => -1), -1);
    });

    test('getOrThrow rethrows the error', () {
      expect(result.getOrThrow, throwsA(same(error)));
      expect(
        const Result<int>.failure('no error').getOrThrow,
        throwsA(isA<StateError>()),
      );
    });

    test('pattern matching', () {
      final text = switch (result) {
        Success(:final data) => 'data $data',
        Failure(:final message) => 'failure $message',
      };
      expect(text, 'failure Not here');
    });
  });

  group('Result.fromError / guard', () {
    test('fromError uses ErrorApi.message by default', () {
      final r = Result<int>.fromError(ConflictApi('taken'));
      expect(r.errorMessage, 'taken');
      expect(r.error, isA<ConflictApi>());
    });

    test('fromError uses toString for other errors', () {
      final r = Result<int>.fromError(const FormatException('bad'));
      expect(r.errorMessage, contains('bad'));
    });

    test('guard captures values and errors', () async {
      expect(await Result.guard(() => 1), const Result.success(1));
      final failed = await Result.guard<int>(
        () async => throw StateError('boom'),
        message: 'Could not load',
      );
      expect(failed.errorMessage, 'Could not load');
      expect(failed.error, isA<StateError>());
      expect(failed.stackTrace, isNotNull);
    });
  });

  group('deprecated Result constructor', () {
    test('creates a success without errors', () {
      final r = Result<int>(data: 1);
      expect(r, const Result.success(1));
    });

    test('creates a failure with an error message or exception', () {
      expect(Result<int>(data: null, errorMessage: 'x').isFailure, isTrue);
      final e = Exception('boom');
      final r = Result<int>(data: null, exception: e);
      expect(r.isFailure, isTrue);
      expect(r.exception, same(e));
    });

    test('rejects null data for non-nullable types', () {
      expect(() => Result<int>(data: null), throwsArgumentError);
    });
  });
}
