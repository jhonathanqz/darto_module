import 'dart:io' show stderr;

import 'package:darto/darto.dart';

import 'error_api.dart';
import 'result.dart';

/// Stores [response] as the current response of [c] (so middlewares, which
/// cannot return a value, can use the helpers too) and returns it.
Response _send(Context c, Response response) {
  c.respond(response);
  return response;
}

/// Signature of the callback invoked for errors that are not [ErrorApi]s.
typedef UnhandledErrorLogger = void Function(
  Object error,
  StackTrace? stackTrace,
);

/// Builds darto [Response]s from data, [Result]s and errors with a consistent
/// JSON format.
///
/// * [success] — `2xx` helpers (`ok`, `created`, `noContent`...).
/// * [error] — `4xx`/`5xx` helpers (`badRequest`, `notFound`...), all using
///   the body produced by [ErrorApi.buildErrorBody].
/// * [errorHandler] — maps any thrown object to a response.
/// * [onError] / [routeNotFound] — ready-made handlers for `app.onError` and
///   `app.notFound`.
/// * [fromResult] — turns a [Result] into a response.
///
/// Every helper sets the response on the [Context] and returns it, so
/// handlers can simply `return` it — and middlewares can call it to
/// short-circuit the request without calling `next()`:
///
/// ```dart
/// router.get('/:id', [], (c) async {
///   final user = await repository.find(c.req.param('id')!);
///   if (user == null) return ResultHandler.error.notFound(c, 'User not found');
///   return ResultHandler.success.ok(c, user.toJson());
/// });
/// ```
abstract final class ResultHandler {
  static const SuccessResponses _success = SuccessResponses._();
  static const ErrorResponses _error = ErrorResponses._();

  /// Helpers for successful (`2xx`) responses.
  static SuccessResponses get success => _success;

  /// Helpers for error (`4xx`/`5xx`) responses.
  static ErrorResponses get error => _error;

  /// Called by [errorHandler] for every error that is not an [ErrorApi]
  /// (those become a generic `500` whose details are never sent to the
  /// client). Defaults to printing the error and stack trace to `stderr`;
  /// replace it to plug in your logger, or set it to `null` to disable it.
  static UnhandledErrorLogger? onUnhandledError = _logToStderr;

  /// Converts any thrown object into an error [Response]:
  ///
  /// * an [ErrorApi] becomes a response with its [ErrorApi.statusCode] and
  ///   [ErrorApi.toJson] body (plus `Retry-After` when applicable);
  /// * a [DartoError] is unwrapped to its `cause`;
  /// * anything else becomes `500 Internal Server Error` with a generic
  ///   message — internal details are only reported to [onUnhandledError].
  ///
  /// ```dart
  /// try {
  ///   return ResultHandler.success.ok(c, await useCase(id));
  /// } catch (e, s) {
  ///   return ResultHandler.errorHandler(c, e, s);
  /// }
  /// ```
  static Response errorHandler(
    Context c,
    Object exception, [
    StackTrace? stackTrace,
  ]) {
    if (exception is DartoError) {
      return errorHandler(c, exception.cause, exception.stackTrace);
    }
    if (exception is ErrorApi) return error.fromError(c, exception);
    onUnhandledError?.call(exception, stackTrace);
    return error.internalServerError(c);
  }

  /// Misspelled name of [errorHandler], kept for compatibility with 0.0.1.
  @Deprecated('Use ResultHandler.errorHandler. Will be removed in 1.0.0.')
  static Response errorHanlder(Context c, Object exception) =>
      errorHandler(c, exception);

  /// An `ErrorHandler` for `app.onError`, so that every uncaught exception is
  /// answered by [errorHandler]:
  ///
  /// ```dart
  /// app.onError(ResultHandler.onError);
  /// ```
  static Response onError(DartoError err, Context c) =>
      errorHandler(c, err.cause, err.stackTrace);

  /// A `Handler` for `app.notFound` that answers unknown routes with the
  /// standard `404` error body:
  ///
  /// ```dart
  /// app.notFound(ResultHandler.routeNotFound);
  /// ```
  static Response routeNotFound(Context c) => error.notFound(
        c,
        'Route ${c.req.method} ${c.req.path} not found',
      );

  /// Converts a [Result] into a [Response].
  ///
  /// * [Success]: its data (transformed by [toJson] when given) is sent with
  ///   [successStatus] (`200` by default); `null` data produces an empty
  ///   body.
  /// * [Failure] whose error is an [ErrorApi] (or a [DartoError] wrapping
  ///   one): answered by [errorHandler].
  /// * Any other [Failure]: answered with [failureStatus] (`400` by default)
  ///   and the failure message; its `params` are sent as `details`.
  static Response fromResult<T>(
    Context c,
    Result<T> result, {
    int successStatus = OK,
    int failureStatus = BAD_REQUEST,
    Object? Function(T data)? toJson,
  }) {
    switch (result) {
      case Success<T>(:final data):
        final body = toJson != null ? toJson(data) : data;
        return success.json(c, body, successStatus);
      case Failure<T>(:final message, :final error, :final params):
        if (error is ErrorApi ||
            (error is DartoError && error.cause is ErrorApi)) {
          return errorHandler(c, error!, result.stackTrace);
        }
        return ResultHandler.error.status(
          c,
          failureStatus,
          message,
          null,
          params,
        );
    }
  }

  static void _logToStderr(Object error, StackTrace? stackTrace) {
    stderr.writeln('[darto_module] Unhandled error: $error');
    if (stackTrace != null) stderr.writeln(stackTrace);
  }
}

/// `2xx` response helpers, available through [ResultHandler.success].
///
/// `body` arguments are JSON-encoded: maps, lists, strings, numbers, booleans
/// and objects exposing a `toJson()` method are supported.
final class SuccessResponses {
  const SuccessResponses._();

  /// A JSON response with an arbitrary [status]; a `null` [body] produces an
  /// empty response.
  Response json(Context c, Object? body, [int status = OK]) => _send(
        c,
        body == null
            ? Response.empty(status: status)
            : Response.json(body, status: status),
      );

  /// `200 OK` with [body] as JSON (`{}` when omitted).
  Response ok(Context c, [Object? body]) => json(c, body ?? const {}, OK);

  /// `200 OK` with an empty body.
  Response emptyOk(Context c) => _send(c, const Response.empty(status: OK));

  /// `201 Created` with [body] as JSON. When [location] is given it is sent
  /// in the `Location` header.
  Response created(Context c, [Object? body, String? location]) => _send(
        c,
        Response.json(
          body ?? const {},
          status: CREATED,
          headers: {if (location != null) 'Location': location},
        ),
      );

  /// `202 Accepted` with [body] as JSON.
  Response accepted(Context c, [Object? body]) =>
      json(c, body ?? const {}, ACCEPTED);

  /// `204 No Content`.
  Response noContent(Context c) =>
      _send(c, const Response.empty(status: NO_CONTENT));

  /// `206 Partial Content` with [body] as JSON.
  Response partialContent(Context c, Object body) =>
      json(c, body, PARTIAL_CONTENT);

  /// `208 Already Reported` with [body] as JSON.
  Response alreadyReported(Context c, [Object? body]) =>
      json(c, body ?? const {}, ALREADY_REPORTED);
}

/// `4xx`/`5xx` response helpers, available through [ResultHandler.error].
///
/// Every helper produces the body described in [ErrorApi.buildErrorBody].
/// `message` may be a `String` (used as the message) or any other
/// JSON-encodable object (sent as `details`, with the default message); it
/// defaults to the status reason phrase.
final class ErrorResponses {
  const ErrorResponses._();

  /// An error response with an arbitrary [statusCode].
  Response status(
    Context c,
    int statusCode, [
    Object? message,
    String? code,
    Object? details,
    Map<String, String> headers = const {},
  ]) {
    final String? text;
    Object? extra = details;
    if (message == null || message is String) {
      text = message as String?;
    } else {
      text = null;
      extra ??= message;
    }
    return _send(
      c,
      Response.json(
        ErrorApi.buildErrorBody(
          statusCode,
          message: text,
          code: code,
          details: extra,
        ),
        status: statusCode,
        headers: headers,
      ),
    );
  }

  /// The response for an [ErrorApi]: its status, its JSON body and, for
  /// [TooManyRequestsApi] / [ServiceUnavailableApi] with a `retryAfter`, a
  /// `Retry-After` header.
  Response fromError(Context c, ErrorApi error) {
    final retryAfter = switch (error) {
      TooManyRequestsApi(:final retryAfter) => retryAfter,
      ServiceUnavailableApi(:final retryAfter) => retryAfter,
      _ => null,
    };
    return _send(
      c,
      Response.json(
        error.toJson(),
        status: error.statusCode,
        headers: {
          if (retryAfter != null) 'Retry-After': '${retryAfter.inSeconds}',
        },
      ),
    );
  }

  /// `400 Bad Request`.
  Response badRequest(Context c, [Object? message, String? code]) =>
      status(c, BAD_REQUEST, message, code);

  /// `401 Unauthorized`.
  Response unauthorized(Context c, [Object? message, String? code]) =>
      status(c, UNAUTHORIZED, message, code);

  /// `403 Forbidden`.
  Response forbidden(Context c, [Object? message, String? code]) =>
      status(c, FORBIDDEN, message, code);

  /// `404 Not Found`.
  Response notFound(Context c, [Object? message, String? code]) =>
      status(c, NOT_FOUND, message, code);

  /// `405 Method Not Allowed`.
  Response methodNotAllowed(Context c, [Object? message, String? code]) =>
      status(c, METHOD_NOT_ALLOWED, message, code);

  /// `406 Not Acceptable`.
  Response notAcceptable(Context c, [Object? message, String? code]) =>
      status(c, NOT_ACCEPTABLE, message, code);

  /// `409 Conflict`.
  Response conflict(Context c, [Object? message, String? code]) =>
      status(c, CONFLICT, message, code);

  /// `409 Conflict`, for resources that already exist.
  Response alreadyExists(Context c, [Object? message, String? code]) =>
      status(c, CONFLICT, message ?? 'Already Exists', code);

  /// `410 Gone`.
  Response gone(Context c, [Object? message, String? code]) =>
      status(c, GONE, message, code);

  /// `411 Length Required`.
  Response lengthRequired(Context c, [Object? message, String? code]) =>
      status(c, LENGTH_REQUIRED, message, code);

  /// `412 Precondition Failed`.
  Response preconditionFailed(Context c, [Object? message, String? code]) =>
      status(c, PRECONDITION_FAILED, message, code);

  /// `413 Payload Too Large`.
  Response payloadTooLarge(Context c, [Object? message, String? code]) =>
      status(c, PAYLOAD_TOO_LARGE, message, code);

  /// `415 Unsupported Media Type`.
  Response unsupportedMediaType(Context c, [Object? message, String? code]) =>
      status(c, UNSUPPORTED_MEDIA_TYPE, message, code);

  /// `417 Expectation Failed`.
  Response expectationFailed(Context c, [Object? message, String? code]) =>
      status(c, EXPECTATION_FAILED, message, code);

  /// `422 Unprocessable Entity`, typically with validation errors in
  /// [details].
  Response unprocessableEntity(
    Context c, [
    Object? message,
    String? code,
    Object? details,
  ]) =>
      status(c, UNPROCESSABLE_ENTITY, message, code, details);

  /// `428 Precondition Required`.
  Response preconditionRequired(Context c, [Object? message, String? code]) =>
      status(c, PRECONDITION_REQUIRED, message, code);

  /// `429 Too Many Requests`, with a `Retry-After` header when [retryAfter]
  /// is given.
  Response tooManyRequests(
    Context c, [
    Object? message,
    Duration? retryAfter,
  ]) =>
      status(c, TOO_MANY_REQUESTS, message, null, null, {
        if (retryAfter != null) 'Retry-After': '${retryAfter.inSeconds}',
      });

  /// `500 Internal Server Error`.
  Response internalServerError(Context c, [Object? message, String? code]) =>
      status(c, INTERNAL_SERVER_ERROR, message, code);

  /// `501 Not Implemented`.
  Response notImplemented(Context c, [Object? message, String? code]) =>
      status(c, NOT_IMPLEMENTED, message, code);

  /// `502 Bad Gateway`.
  Response badGateway(Context c, [Object? message, String? code]) =>
      status(c, BAD_GATEWAY, message, code);

  /// `503 Service Unavailable`, with a `Retry-After` header when
  /// [retryAfter] is given.
  Response serviceUnavailable(
    Context c, [
    Object? message,
    Duration? retryAfter,
  ]) =>
      status(c, SERVICE_UNAVAILABLE, message, null, null, {
        if (retryAfter != null) 'Retry-After': '${retryAfter.inSeconds}',
      });

  /// `504 Gateway Timeout`.
  Response gatewayTimeout(Context c, [Object? message, String? code]) =>
      status(c, GATEWAY_TIMEOUT, message, code);
}
