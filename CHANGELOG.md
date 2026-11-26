## 0.1.0

Compatibility release for **darto 1.x** plus a much more complete module,
DI and error-handling API. See the
[migration guide](README.md#migrating-from-001-to-010) for step-by-step
upgrade instructions.

### Breaking changes

- **Requires `darto: ^1.0.0`.** darto 1.x replaced the Express-style
  `(Request req, Response res)` handlers with Hono-style
  `Response Function(Context c)` handlers, so:
  - `ResultHandler.success.*` / `ResultHandler.error.*` now take a darto
    `Context` (instead of the old `Response`) and **return** the `Response`
    (`return ResultHandler.success.ok(c, data);`).
  - `ResultHandler.errorHandler` (and the deprecated `errorHanlder`) take a
    `Context` and return a `Response`.
  - Mount legacy modules with `app.route('/path', MyModule().init)` (darto 1.x
    has no `app.use(path, builder)`), or better, with `DartoModular`.
- **Error responses use a new, consistent JSON body**:
  `{"statusCode": 404, "error": "Not Found", "message": "...", "code": "...", "details": ...}`
  (`code`/`details` only when set). Unknown exceptions are answered with a
  generic `500` that never leaks the exception text.
- **The `injectfy` dependency was removed.** `Injector` is now a
  self-contained, hierarchical container instead of an `abstract class`
  implementing `Injectfy`. In 0.0.1 the wrapper did not work: `DartoModule.init`
  threw `type 'Injectfy' is not a subtype of type 'Injector'` and `i.get()`
  did not compile. The registration API (`registerSingleton`,
  `registerFactory`, `registerMock`, `unregister`, `call`) keeps its names.
  - `registerFactory` now returns a **new instance on every lookup** (injectfy
    cached the first instance). Use `registerLazySingleton` for the old
    behaviour.
  - `unregister` now returns a `Future` (it disposes the instance).
- Module binds registered in `onBinds` now live in a **module scope** (a child
  injector) instead of the global injector. Register application-wide
  dependencies in `DartoModule.exportedBinds` or in `DartoModular(binds: ...)`.
- `Result` is now a `sealed` class with `Success` and `Failure` subclasses,
  so it can no longer be extended or implemented. `Result.success` /
  `Result.failure` keep working; `Result.failure`'s third positional parameter
  was widened from `Exception?` to `Object? error` and a fourth
  `StackTrace? stackTrace` parameter was added.
- `ErrorApi` subclasses now carry a `statusCode` (custom subclasses without
  one default to `500`).
- Package is now **pure Dart**: the Flutter SDK dependency was removed
  (it made the package unusable in Dart-only backends). Minimum SDK is
  Dart 3.0.

### Added

- `DartoModular`: bootstraps an app from a list of `ModuleRoute`s, owns the
  root injector, installs the global error / not-found handlers and disposes
  everything with `dispose()`.
- `DartoModule`:
  - `imports` (dependency modules, whose `exportedBinds` are registered once
    per application) and `modules` (nested modules mounted under the module
    path).
  - `middlewares` applied to every route of the module and of its nested
    modules (without leaking to other modules), via the new `ModuleRouter`.
  - Lifecycle hooks `exportedBinds`, `onReady` and `onDispose`, plus
    `mount(router, parentInjector)`, `dispose()`, `injector` and `scopes`.
  - `onBinds` is no longer abstract.
- `Injector`: `registerLazySingleton`, `registerInstance`, `tryGet`,
  `isRegistered`, scopes (`createScope`, `parent`, `root`), `dispose`/`reset`
  with automatic disposal of `Disposable` instances or custom `dispose`
  callbacks, and `DependencyNotFoundException`.
- `Result`: `isSuccess`, `isFailure`, `when`, `fold`, `map`, `flatMap`,
  `getOrNull`, `getOrElse`, `getOrThrow`, `error`, `stackTrace`,
  `Result.fromError`, `Result.guard`, equality and pattern matching
  (`Success(:final data)` / `Failure(:final message)`).
- `ErrorApi`: `statusCode`, optional `code` and `details`, `toJson()`,
  `ErrorApi.buildErrorBody` and `ErrorApi.reasonPhraseOf`; new errors
  `BadRequestApi` (400), `UnauthorizedApi` (401), `ForbiddenApi` (403),
  `MethodNotAllowedApi` (405), `GoneApi` (410), `PreconditionFailedApi` (412),
  `UnsupportedMediaTypeApi` (415), `UnprocessableEntityApi` (422),
  `NotImplementedApi` (501), `BadGatewayApi` (502), `ServiceUnavailableApi`
  (503), `GatewayTimeoutApi` (504) and `HttpErrorApi` (any status);
  `retryAfter` on `TooManyRequestsApi` / `ServiceUnavailableApi`.
- `ResultHandler`:
  - `errorHandler` (correct spelling) mapping **any** `ErrorApi` to its status,
    unwrapping `DartoError`, logging unknown errors through
    `onUnhandledError`.
  - `onError` / `routeNotFound` ready to pass to `app.onError` /
    `app.notFound`.
  - `fromResult` to turn a `Result` into a response.
  - Success helpers `json`, `partialContent`, and a `Location` header for
    `created`.
  - Error helpers `status`, `fromError`, `methodNotAllowed`, `gone`,
    `payloadTooLarge`, `unsupportedMediaType`, `unprocessableEntity`,
    `serviceUnavailable`, `gatewayTimeout`; optional `code` argument and
    `Retry-After` support.
  - Helpers also set the response on the `Context`, so they can be used to
    short-circuit requests from middlewares.
- Dartdoc for the whole public API, a runnable `example/`, and unit and
  integration tests.

### Deprecated

- `ResultHandler.errorHanlder` → `ResultHandler.errorHandler`.
- `UnAuthorizedApi` → `UnauthorizedApi`; `PreconditionApi` →
  `PreconditionFailedApi`; `ExceptionApi` → `BadRequestApi`.
- App-specific `UpdateRecognitionApi` and `UpdatePasswordNotFoundApi`, and the
  ambiguous `NotCreatedApi` (still mapped to 404).
- The unnamed `Result(...)` constructor → `Result.success` / `Result.failure`.
- `DartoModule.binds()` / `DartoModule.configureRoutes()` → `init` /
  `DartoModular`.

All deprecated APIs keep working and will be removed in 1.0.0.

### Fixed

- README image pointed to a non-existent `assets/darto_module.png`; images now
  use absolute URLs so they render on pub.dev.
- The README `Result.failure('...', error)` example passed the error as the
  `params` map.
- IDE files (`darto_module.iml`) are no longer tracked or published.

## 0.0.1

- Initial release: `DartoModule` (routes + binds per module), `Injector`
  (wrapper around `injectfy`), `Result<T>`, `ResultHandler` success/error
  response helpers and `ErrorApi` exceptions, for darto 0.0.x.
