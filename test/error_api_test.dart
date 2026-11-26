// ignore_for_file: deprecated_member_use_from_same_package

import 'package:darto_module/darto_module.dart';
import 'package:test/test.dart';

class PaymentRequiredApi extends ErrorApi {
  PaymentRequiredApi(super.message) : super(statusCode: 402);
}

class LegacyCustomApi extends ErrorApi {
  LegacyCustomApi(super.message);
}

void main() {
  test('every built-in error maps to its status code', () {
    final cases = <ErrorApi, int>{
      BadRequestApi('x'): 400,
      UnauthorizedApi('x'): 401,
      ForbiddenApi('x'): 403,
      NotFoundApi('x'): 404,
      MethodNotAllowedApi('x'): 405,
      ConflictApi('x'): 409,
      AlreadyExistsApi('x'): 409,
      GoneApi('x'): 410,
      LengthRequiredApi('x'): 411,
      PreconditionFailedApi('x'): 412,
      UnsupportedMediaTypeApi('x'): 415,
      UnprocessableEntityApi('x'): 422,
      PreconditionRequiredApi('x'): 428,
      TooManyRequestsApi('x'): 429,
      InternalServerErrorApi('x'): 500,
      NotImplementedApi('x'): 501,
      BadGatewayApi('x'): 502,
      ServiceUnavailableApi('x'): 503,
      GatewayTimeoutApi('x'): 504,
      HttpErrorApi(418, 'x'): 418,
      PaymentRequiredApi('x'): 402,
    };
    cases.forEach((error, status) {
      expect(error.statusCode, status, reason: '${error.runtimeType}');
      expect(error.message, 'x');
      expect(error.toJson()['statusCode'], status);
    });
  });

  test('deprecated 0.0.1 errors keep their statuses', () {
    expect(UnAuthorizedApi('x').statusCode, 401);
    expect(PreconditionApi('x').statusCode, 412);
    expect(ExceptionApi('x').statusCode, 400);
    expect(UpdateRecognitionApi('x').statusCode, 400);
    expect(UpdatePasswordNotFoundApi('x').statusCode, 404);
    expect(NotCreatedApi('x').statusCode, 404);
    expect(AlreadyExistsApi('x'), isA<ConflictApi>());
  });

  test('custom subclasses without a status default to 500', () {
    expect(LegacyCustomApi('x').statusCode, 500);
  });

  test('toJson produces the standard error body', () {
    final error = NotFoundApi(
      'User 1 not found',
      code: 'USER_NOT_FOUND',
      details: {'id': 1},
    );
    expect(error.toJson(), {
      'statusCode': 404,
      'error': 'Not Found',
      'message': 'User 1 not found',
      'code': 'USER_NOT_FOUND',
      'details': {'id': 1},
    });
    expect(BadRequestApi('bad').toJson(), {
      'statusCode': 400,
      'error': 'Bad Request',
      'message': 'bad',
    });
    expect(error.reason, 'Not Found');
    expect(error.toString(), contains('404'));
  });

  test('buildErrorBody defaults the message to the reason phrase', () {
    expect(ErrorApi.buildErrorBody(503), {
      'statusCode': 503,
      'error': 'Service Unavailable',
      'message': 'Service Unavailable',
    });
    expect(ErrorApi.reasonPhraseOf(499), 'Error');
  });

  test('errors are Exceptions', () {
    expect(NotFoundApi('x'), isA<Exception>());
  });
}
