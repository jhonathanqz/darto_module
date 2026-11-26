// ignore_for_file: deprecated_member_use_from_same_package

import 'package:darto/darto.dart';
import 'package:darto_module/darto_module.dart';
import 'package:test/test.dart';

import 'support/test_server.dart';

void main() {
  late TestServer server;
  final unhandled = <Object>[];

  setUpAll(() async {
    ResultHandler.onUnhandledError = (error, _) => unhandled.add(error);
    final app = Darto()
      ..onError(ResultHandler.onError)
      ..notFound(ResultHandler.routeNotFound);

    final s = ResultHandler.success;
    final e = ResultHandler.error;

    // Success helpers.
    app.get('/ok', [], (c) => s.ok(c, {'a': 1}));
    app.get('/ok-empty-map', [], (c) => s.ok(c));
    app.get('/ok-list', [], (c) => s.ok(c, [1, 2]));
    app.get('/ok-object', [], (c) => s.ok(c, const _Dto('x')));
    app.get('/empty-ok', [], (c) => s.emptyOk(c));
    app.get('/created', [], (c) => s.created(c, {'id': 1}, '/items/1'));
    app.get('/accepted', [], (c) => s.accepted(c, {'job': 'q'}));
    app.get('/no-content', [], (c) => s.noContent(c));
    app.get('/partial', [], (c) => s.partialContent(c, [1]));
    app.get('/already-reported', [], (c) => s.alreadyReported(c, {}));
    app.get('/json-418', [], (c) => s.json(c, {'tea': true}, 418));

    // Error helpers.
    final errorRoutes = <String, Response Function(Context)>{
      'badRequest': (c) => e.badRequest(c),
      'unauthorized': (c) => e.unauthorized(c),
      'forbidden': (c) => e.forbidden(c),
      'notFound': (c) => e.notFound(c),
      'methodNotAllowed': (c) => e.methodNotAllowed(c),
      'notAcceptable': (c) => e.notAcceptable(c),
      'conflict': (c) => e.conflict(c),
      'alreadyExists': (c) => e.alreadyExists(c),
      'gone': (c) => e.gone(c),
      'lengthRequired': (c) => e.lengthRequired(c),
      'preconditionFailed': (c) => e.preconditionFailed(c),
      'payloadTooLarge': (c) => e.payloadTooLarge(c),
      'unsupportedMediaType': (c) => e.unsupportedMediaType(c),
      'expectationFailed': (c) => e.expectationFailed(c),
      'unprocessableEntity': (c) => e.unprocessableEntity(c),
      'preconditionRequired': (c) => e.preconditionRequired(c),
      'tooManyRequests': (c) => e.tooManyRequests(c),
      'internalServerError': (c) => e.internalServerError(c),
      'notImplemented': (c) => e.notImplemented(c),
      'badGateway': (c) => e.badGateway(c),
      'serviceUnavailable': (c) => e.serviceUnavailable(c),
      'gatewayTimeout': (c) => e.gatewayTimeout(c),
    };
    errorRoutes.forEach((name, h) => app.get('/error/$name', [], h));
    app.get(
      '/error/custom',
      [],
      (c) => e.notFound(c, 'User not found', 'USER_NOT_FOUND'),
    );
    app.get('/error/map', [], (c) => e.badRequest(c, {'field': 'name'}));
    app.get(
      '/error/validation',
      [],
      (c) => e.unprocessableEntity(c, 'Invalid', 'VALIDATION', {'a': 'b'}),
    );
    app.get(
      '/error/retry',
      [],
      (c) => e.tooManyRequests(c, 'Slow down', const Duration(seconds: 30)),
    );

    // errorHandler / onError.
    app.get('/throw/api', [], (c) => throw ForbiddenApi('No access'));
    app.get(
      '/throw/retry',
      [],
      (c) => throw TooManyRequestsApi(
        'Later',
        retryAfter: const Duration(seconds: 5),
      ),
    );
    app.get(
      '/throw/internal',
      [],
      (c) => throw StateError('db password is hunter2'),
    );
    app.get('/catch', [], (c) {
      try {
        throw ConflictApi('Taken', code: 'TAKEN');
      } catch (error, stack) {
        return ResultHandler.errorHandler(c, error, stack);
      }
    });
    app.get(
      '/legacy-handler',
      [],
      (c) => ResultHandler.errorHanlder(c, GoneApi('Bye')),
    );

    // fromResult.
    app.get(
      '/result/success',
      [],
      (c) => ResultHandler.fromResult(c, const Result.success({'ok': true})),
    );
    app.get(
      '/result/created',
      [],
      (c) => ResultHandler.fromResult(
        c,
        const Result.success(_Dto('y')),
        successStatus: CREATED,
        toJson: (d) => {'name': d.name, 'mapped': true},
      ),
    );
    app.get(
      '/result/null',
      [],
      (c) => ResultHandler.fromResult<String?>(c, const Result.success(null)),
    );
    app.get(
      '/result/api-failure',
      [],
      (c) => ResultHandler.fromResult(
        c,
        Result<int>.failure('ignored', null, NotFoundApi('Missing')),
      ),
    );
    app.get(
      '/result/plain-failure',
      [],
      (c) => ResultHandler.fromResult(
        c,
        const Result<int>.failure('Invalid input', {'field': 'email'}),
      ),
    );
    app.get(
      '/result/custom-failure-status',
      [],
      (c) => ResultHandler.fromResult(
        c,
        Result<int>.failure('Upstream failed', null, StateError('x')),
        failureStatus: BAD_GATEWAY,
      ),
    );

    // Helpers in middlewares short-circuit the request.
    app.get(
      '/guarded',
      [
        (c, next) async {
          ResultHandler.error.unauthorized(c, 'No token');
        },
      ],
      (c) => s.ok(c),
    );

    server = await TestServer.start(app);
  });

  tearDownAll(() async {
    ResultHandler.onUnhandledError = null;
    await server.close();
  });

  group('success helpers', () {
    test('ok', () async {
      final r = await server.get('/ok');
      expect(r.statusCode, 200);
      expect(r.headers.contentType?.mimeType, 'application/json');
      expect(r.json, {'a': 1});
      expect((await server.get('/ok-empty-map')).json, <String, Object?>{});
      expect((await server.get('/ok-list')).json, [1, 2]);
      expect((await server.get('/ok-object')).json, {'name': 'x'});
    });

    test('emptyOk / noContent', () async {
      final empty = await server.get('/empty-ok');
      expect(empty.statusCode, 200);
      expect(empty.body, isEmpty);
      final none = await server.get('/no-content');
      expect(none.statusCode, 204);
      expect(none.body, isEmpty);
    });

    test('created sets the Location header', () async {
      final r = await server.get('/created');
      expect(r.statusCode, 201);
      expect(r.headers.value('location'), '/items/1');
      expect(r.json, {'id': 1});
    });

    test('accepted / partialContent / alreadyReported / json', () async {
      expect((await server.get('/accepted')).statusCode, 202);
      expect((await server.get('/partial')).statusCode, 206);
      expect((await server.get('/already-reported')).statusCode, 208);
      final teapot = await server.get('/json-418');
      expect(teapot.statusCode, 418);
      expect(teapot.json, {'tea': true});
    });
  });

  group('error helpers', () {
    const expected = {
      'badRequest': 400,
      'unauthorized': 401,
      'forbidden': 403,
      'notFound': 404,
      'methodNotAllowed': 405,
      'notAcceptable': 406,
      'conflict': 409,
      'alreadyExists': 409,
      'gone': 410,
      'lengthRequired': 411,
      'preconditionFailed': 412,
      'payloadTooLarge': 413,
      'unsupportedMediaType': 415,
      'expectationFailed': 417,
      'unprocessableEntity': 422,
      'preconditionRequired': 428,
      'tooManyRequests': 429,
      'internalServerError': 500,
      'notImplemented': 501,
      'badGateway': 502,
      'serviceUnavailable': 503,
      'gatewayTimeout': 504,
    };

    test('every helper answers its status with the standard body', () async {
      for (final MapEntry(key: name, value: status) in expected.entries) {
        final r = await server.get('/error/$name');
        expect(r.statusCode, status, reason: name);
        final body = r.jsonMap;
        expect(body['statusCode'], status, reason: name);
        expect(body['error'], ErrorApi.reasonPhraseOf(status), reason: name);
        expect(body['message'], isA<String>(), reason: name);
      }
    });

    test('message, code and details', () async {
      expect((await server.get('/error/custom')).json, {
        'statusCode': 404,
        'error': 'Not Found',
        'message': 'User not found',
        'code': 'USER_NOT_FOUND',
      });
      expect((await server.get('/error/map')).json, {
        'statusCode': 400,
        'error': 'Bad Request',
        'message': 'Bad Request',
        'details': {'field': 'name'},
      });
      expect((await server.get('/error/validation')).jsonMap['details'], {
        'a': 'b',
      });
    });

    test('tooManyRequests sends Retry-After', () async {
      final r = await server.get('/error/retry');
      expect(r.statusCode, 429);
      expect(r.headers.value('retry-after'), '30');
    });
  });

  group('errorHandler', () {
    test('maps thrown ErrorApi through app.onError', () async {
      final r = await server.get('/throw/api');
      expect(r.statusCode, 403);
      expect(r.json, {
        'statusCode': 403,
        'error': 'Forbidden',
        'message': 'No access',
      });
    });

    test('adds Retry-After for errors with retryAfter', () async {
      final r = await server.get('/throw/retry');
      expect(r.statusCode, 429);
      expect(r.headers.value('retry-after'), '5');
    });

    test('unknown errors become a generic 500 without leaking', () async {
      unhandled.clear();
      final r = await server.get('/throw/internal');
      expect(r.statusCode, 500);
      expect(r.json, {
        'statusCode': 500,
        'error': 'Internal Server Error',
        'message': 'Internal Server Error',
      });
      expect(r.body, isNot(contains('hunter2')));
      expect(unhandled.single, isA<StateError>());
    });

    test('can be called directly and through the deprecated name', () async {
      final r = await server.get('/catch');
      expect(r.statusCode, 409);
      expect(r.jsonMap['code'], 'TAKEN');
      expect((await server.get('/legacy-handler')).statusCode, 410);
    });

    test('routeNotFound answers unknown routes', () async {
      final r = await server.get('/does-not-exist');
      expect(r.statusCode, 404);
      expect(r.jsonMap['message'], 'Route GET /does-not-exist not found');
    });
  });

  group('fromResult', () {
    test('success', () async {
      final r = await server.get('/result/success');
      expect(r.statusCode, 200);
      expect(r.json, {'ok': true});
    });

    test('success with status and toJson', () async {
      final r = await server.get('/result/created');
      expect(r.statusCode, 201);
      expect(r.json, {'name': 'y', 'mapped': true});
    });

    test('success with null data sends an empty body', () async {
      final r = await server.get('/result/null');
      expect(r.statusCode, 200);
      expect(r.body, isEmpty);
    });

    test('failure with an ErrorApi uses its status', () async {
      final r = await server.get('/result/api-failure');
      expect(r.statusCode, 404);
      expect(r.jsonMap['message'], 'Missing');
    });

    test('plain failure uses failureStatus and params as details', () async {
      final r = await server.get('/result/plain-failure');
      expect(r.statusCode, 400);
      expect(r.json, {
        'statusCode': 400,
        'error': 'Bad Request',
        'message': 'Invalid input',
        'details': {'field': 'email'},
      });
      final custom = await server.get('/result/custom-failure-status');
      expect(custom.statusCode, 502);
      expect(custom.jsonMap['message'], 'Upstream failed');
    });
  });

  test('helpers short-circuit requests from middlewares', () async {
    final r = await server.get('/guarded');
    expect(r.statusCode, 401);
    expect(r.jsonMap['message'], 'No token');
  });
}

class _Dto {
  const _Dto(this.name);

  final String name;

  Map<String, Object?> toJson() => {'name': name};
}
