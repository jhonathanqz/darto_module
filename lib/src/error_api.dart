/// Standard reason phrases for the HTTP status codes used by this package.
const Map<int, String> _reasonPhrases = {
  400: 'Bad Request',
  401: 'Unauthorized',
  402: 'Payment Required',
  403: 'Forbidden',
  404: 'Not Found',
  405: 'Method Not Allowed',
  406: 'Not Acceptable',
  407: 'Proxy Authentication Required',
  408: 'Request Timeout',
  409: 'Conflict',
  410: 'Gone',
  411: 'Length Required',
  412: 'Precondition Failed',
  413: 'Payload Too Large',
  414: 'URI Too Long',
  415: 'Unsupported Media Type',
  416: 'Range Not Satisfiable',
  417: 'Expectation Failed',
  418: "I'm a teapot",
  421: 'Misdirected Request',
  422: 'Unprocessable Entity',
  423: 'Locked',
  424: 'Failed Dependency',
  425: 'Too Early',
  426: 'Upgrade Required',
  428: 'Precondition Required',
  429: 'Too Many Requests',
  431: 'Request Header Fields Too Large',
  451: 'Unavailable For Legal Reasons',
  500: 'Internal Server Error',
  501: 'Not Implemented',
  502: 'Bad Gateway',
  503: 'Service Unavailable',
  504: 'Gateway Timeout',
  505: 'HTTP Version Not Supported',
  506: 'Variant Also Negotiates',
  507: 'Insufficient Storage',
  508: 'Loop Detected',
  510: 'Not Extended',
  511: 'Network Authentication Required',
};

/// Base class of all HTTP-aware errors.
///
/// Throw (or return inside a failed `Result`) a subclass of [ErrorApi] from
/// anywhere in your use cases, repositories or controllers; `ResultHandler`
/// turns it into a JSON error response with the matching [statusCode]:
///
/// ```json
/// {
///   "statusCode": 404,
///   "error": "Not Found",
///   "message": "User 42 not found",
///   "code": "USER_NOT_FOUND",
///   "details": {"id": 42}
/// }
/// ```
///
/// `code` and `details` are only present when set.
///
/// Create your own errors by extending one of the built-in classes, or
/// [ErrorApi] itself:
///
/// ```dart
/// class InsufficientFundsApi extends ErrorApi {
///   InsufficientFundsApi(super.message, {super.details})
///       : super(statusCode: 402, code: 'INSUFFICIENT_FUNDS');
/// }
/// ```
abstract class ErrorApi implements Exception {
  /// Creates an error with a client-facing [message].
  ///
  /// [statusCode] defaults to `500` so that subclasses written for
  /// `darto_module` 0.0.1 (which had no status code) keep working.
  ErrorApi(
    this.message, {
    this.statusCode = 500,
    this.code,
    this.details,
  }) : assert(
          statusCode >= 400 && statusCode <= 599,
          'ErrorApi.statusCode must be a 4xx or 5xx status',
        );

  /// Human readable, client-facing description of the error.
  ///
  /// It is sent to the client as-is, so never put secrets or internal
  /// details in it.
  final String message;

  /// HTTP status code sent to the client (4xx or 5xx).
  final int statusCode;

  /// Optional machine readable error code, e.g. `USER_NOT_FOUND`.
  final String? code;

  /// Optional extra, JSON-encodable information (validation errors, ids...).
  final Object? details;

  /// Standard reason phrase of [statusCode], e.g. `Not Found`.
  String get reason => reasonPhraseOf(statusCode);

  /// The JSON body sent to the client for this error.
  Map<String, Object?> toJson() => buildErrorBody(
        statusCode,
        message: message,
        code: code,
        details: details,
      );

  /// Returns the standard reason phrase of an HTTP [statusCode], or `Error`
  /// for unknown codes.
  static String reasonPhraseOf(int statusCode) =>
      _reasonPhrases[statusCode] ?? 'Error';

  /// Builds the error body used for every error response of this package.
  ///
  /// [message] defaults to the reason phrase of [statusCode]. `code` and
  /// `details` are omitted when `null`.
  static Map<String, Object?> buildErrorBody(
    int statusCode, {
    String? message,
    String? code,
    Object? details,
  }) {
    final reason = reasonPhraseOf(statusCode);
    return <String, Object?>{
      'statusCode': statusCode,
      'error': reason,
      'message': message ?? reason,
      if (code != null) 'code': code,
      if (details != null) 'details': details,
    };
  }

  @override
  String toString() =>
      '$runtimeType($statusCode${code == null ? '' : ' $code'}): $message';
}

/// An [ErrorApi] with an arbitrary [statusCode], for statuses without a
/// dedicated class.
///
/// ```dart
/// throw HttpErrorApi(402, 'Your plan does not include this feature');
/// ```
class HttpErrorApi extends ErrorApi {
  /// Creates an error for any 4xx/5xx [statusCode].
  HttpErrorApi(int statusCode, super.message, {super.code, super.details})
      : super(statusCode: statusCode);
}

// ── 4xx ─────────────────────────────────────────────────────────────────────

/// `400 Bad Request` — the request is malformed or invalid.
class BadRequestApi extends ErrorApi {
  /// Creates a `400 Bad Request` error.
  BadRequestApi(super.message, {super.code, super.details})
      : super(statusCode: 400);
}

/// `401 Unauthorized` — authentication is missing or invalid.
class UnauthorizedApi extends ErrorApi {
  /// Creates a `401 Unauthorized` error.
  UnauthorizedApi(super.message, {super.code, super.details})
      : super(statusCode: 401);
}

/// `403 Forbidden` — authenticated, but not allowed to perform the action.
class ForbiddenApi extends ErrorApi {
  /// Creates a `403 Forbidden` error.
  ForbiddenApi(super.message, {super.code, super.details})
      : super(statusCode: 403);
}

/// `404 Not Found` — the requested resource does not exist.
class NotFoundApi extends ErrorApi {
  /// Creates a `404 Not Found` error.
  NotFoundApi(super.message, {super.code, super.details})
      : super(statusCode: 404);
}

/// `405 Method Not Allowed` — the resource does not support the HTTP method.
class MethodNotAllowedApi extends ErrorApi {
  /// Creates a `405 Method Not Allowed` error.
  MethodNotAllowedApi(super.message, {super.code, super.details})
      : super(statusCode: 405);
}

/// `409 Conflict` — the request conflicts with the current resource state.
class ConflictApi extends ErrorApi {
  /// Creates a `409 Conflict` error.
  ConflictApi(super.message, {super.code, super.details})
      : super(statusCode: 409);
}

/// `409 Conflict` — the resource being created already exists.
class AlreadyExistsApi extends ConflictApi {
  /// Creates a `409 Conflict` error for duplicated resources.
  AlreadyExistsApi(super.message, {super.code, super.details});
}

/// `410 Gone` — the resource existed but was permanently removed.
class GoneApi extends ErrorApi {
  /// Creates a `410 Gone` error.
  GoneApi(super.message, {super.code, super.details}) : super(statusCode: 410);
}

/// `411 Length Required` — the request must declare a `Content-Length`.
class LengthRequiredApi extends ErrorApi {
  /// Creates a `411 Length Required` error.
  LengthRequiredApi(super.message, {super.code, super.details})
      : super(statusCode: 411);
}

/// `412 Precondition Failed` — a conditional header (e.g. `If-Match`)
/// evaluated to false.
class PreconditionFailedApi extends ErrorApi {
  /// Creates a `412 Precondition Failed` error.
  PreconditionFailedApi(super.message, {super.code, super.details})
      : super(statusCode: 412);
}

/// `415 Unsupported Media Type` — the request body format is not supported.
class UnsupportedMediaTypeApi extends ErrorApi {
  /// Creates a `415 Unsupported Media Type` error.
  UnsupportedMediaTypeApi(super.message, {super.code, super.details})
      : super(statusCode: 415);
}

/// `422 Unprocessable Entity` — the body is well formed but semantically
/// invalid (typically validation errors, passed in `details`).
class UnprocessableEntityApi extends ErrorApi {
  /// Creates a `422 Unprocessable Entity` error.
  UnprocessableEntityApi(super.message, {super.code, super.details})
      : super(statusCode: 422);
}

/// `428 Precondition Required` — the request must be conditional.
class PreconditionRequiredApi extends ErrorApi {
  /// Creates a `428 Precondition Required` error.
  PreconditionRequiredApi(super.message, {super.code, super.details})
      : super(statusCode: 428);
}

/// `429 Too Many Requests` — the client is being rate limited.
class TooManyRequestsApi extends ErrorApi {
  /// Creates a `429 Too Many Requests` error.
  ///
  /// When [retryAfter] is set, error responses include a `Retry-After`
  /// header with its value in whole seconds.
  TooManyRequestsApi(super.message,
      {super.code, super.details, this.retryAfter})
      : super(statusCode: 429);

  /// How long the client should wait before retrying.
  final Duration? retryAfter;
}

// ── 5xx ─────────────────────────────────────────────────────────────────────

/// `500 Internal Server Error` — an unexpected server-side failure.
class InternalServerErrorApi extends ErrorApi {
  /// Creates a `500 Internal Server Error` error.
  InternalServerErrorApi(super.message, {super.code, super.details})
      : super(statusCode: 500);
}

/// `501 Not Implemented` — the server does not support the functionality.
class NotImplementedApi extends ErrorApi {
  /// Creates a `501 Not Implemented` error.
  NotImplementedApi(super.message, {super.code, super.details})
      : super(statusCode: 501);
}

/// `502 Bad Gateway` — an upstream server returned an invalid response.
class BadGatewayApi extends ErrorApi {
  /// Creates a `502 Bad Gateway` error.
  BadGatewayApi(super.message, {super.code, super.details})
      : super(statusCode: 502);
}

/// `503 Service Unavailable` — the server is temporarily unable to handle
/// the request (maintenance, overload, dependency down...).
class ServiceUnavailableApi extends ErrorApi {
  /// Creates a `503 Service Unavailable` error.
  ///
  /// When [retryAfter] is set, error responses include a `Retry-After`
  /// header with its value in whole seconds.
  ServiceUnavailableApi(super.message,
      {super.code, super.details, this.retryAfter})
      : super(statusCode: 503);

  /// How long the client should wait before retrying.
  final Duration? retryAfter;
}

/// `504 Gateway Timeout` — an upstream server did not answer in time.
class GatewayTimeoutApi extends ErrorApi {
  /// Creates a `504 Gateway Timeout` error.
  GatewayTimeoutApi(super.message, {super.code, super.details})
      : super(statusCode: 504);
}

// ── Deprecated (0.0.1) ──────────────────────────────────────────────────────

/// Former name of [UnauthorizedApi].
@Deprecated('Use UnauthorizedApi. Will be removed in 1.0.0.')
typedef UnAuthorizedApi = UnauthorizedApi;

/// Former name of [PreconditionFailedApi].
@Deprecated('Use PreconditionFailedApi. Will be removed in 1.0.0.')
typedef PreconditionApi = PreconditionFailedApi;

/// Generic `400 Bad Request` error from 0.0.1.
@Deprecated('Use BadRequestApi. Will be removed in 1.0.0.')
class ExceptionApi extends BadRequestApi {
  /// Creates a `400 Bad Request` error.
  ExceptionApi(super.message);
}

/// Application-specific error from 0.0.1, mapped to `400 Bad Request`.
@Deprecated('Application specific. Extend BadRequestApi in your app instead. '
    'Will be removed in 1.0.0.')
class UpdateRecognitionApi extends BadRequestApi {
  /// Creates a `400 Bad Request` error.
  UpdateRecognitionApi(super.message);
}

/// Application-specific error from 0.0.1, mapped to `404 Not Found`.
@Deprecated('Application specific. Extend NotFoundApi in your app instead. '
    'Will be removed in 1.0.0.')
class UpdatePasswordNotFoundApi extends NotFoundApi {
  /// Creates a `404 Not Found` error.
  UpdatePasswordNotFoundApi(super.message);
}

/// Error from 0.0.1 for resources that could not be created. Kept mapped to
/// `404 Not Found` for backwards compatibility.
@Deprecated('Ambiguous status. Use UnprocessableEntityApi, ConflictApi or '
    'InternalServerErrorApi depending on the cause. Will be removed in 1.0.0.')
class NotCreatedApi extends NotFoundApi {
  /// Creates a `404 Not Found` error.
  NotCreatedApi(super.message);
}
