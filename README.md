<div align="center" id="top">
  <img src="https://raw.githubusercontent.com/jhonathanqz/darto_module/main/assets/darto_modular.png" alt="Darto Module" height="160" />
</div>

<h1 align="center">Darto Module</h1>

<p align="center">
  <a href="https://pub.dev/packages/darto_module"><img src="https://img.shields.io/pub/v/darto_module.svg" alt="pub version"></a>
  <a href="https://pub.dev/packages/darto_module/score"><img src="https://img.shields.io/pub/points/darto_module" alt="pub points"></a>
  <a href="https://pub.dev/packages/darto"><img src="https://img.shields.io/badge/darto-%5E1.0.0-blue" alt="darto ^1.0.0"></a>
  <a href="https://dart.dev"><img src="https://img.shields.io/badge/dart-%3E%3D3.0-0175C2?logo=dart" alt="Dart >= 3.0"></a>
  <a href="https://github.com/jhonathanqz/darto_module/blob/main/LICENSE"><img src="https://img.shields.io/github/license/jhonathanqz/darto_module" alt="license: MIT"></a>
</p>

<p align="center">
  Modular architecture, scoped dependency injection, a sealed <code>Result</code> type and
  consistent JSON error responses for <a href="https://pub.dev/packages/darto">darto</a> servers.
</p>

---

## Table of contents

- [About](#about)
- [Features](#features)
- [Installation](#installation)
- [Quick start](#quick-start)
- [Project structure](#project-structure)
- [Usage](#usage)
  - [Modules](#modules)
  - [Nested modules](#nested-modules)
  - [Dependency injection and scopes](#dependency-injection-and-scopes)
  - [Module middlewares](#module-middlewares)
  - [Lifecycle and disposal](#lifecycle-and-disposal)
  - [Result in use cases and repositories](#result-in-use-cases-and-repositories)
  - [ResultHandler: success and error responses](#resulthandler-success-and-error-responses)
  - [Custom errors](#custom-errors)
  - [Global error handling](#global-error-handling)
- [API reference](#api-reference)
  - [ResultHandler.success](#resulthandlersuccess)
  - [ResultHandler.error](#resulthandlererror)
  - [ErrorApi classes](#errorapi-classes)
  - [Error body](#error-body)
- [Migrating from 0.0.1 to 0.1.0](#migrating-from-001-to-010)
- [Contributing](#contributing)
- [License](#license)

## About

**Darto Module** is an extension for [darto](https://pub.dev/packages/darto), the
Express/Hono-like web framework for Dart. It does not replace darto: it adds a
thin layer to organise medium and large APIs into **independent, reusable
feature modules**, each with its own dependencies, routes and middlewares.

## Features

- **Modules** — group the routes, dependencies and middlewares of a feature in a
  `DartoModule` and mount it under a path prefix.
- **Nested and imported modules** — mount modules inside modules (`modules`) and
  share dependencies between them (`imports` + `exportedBinds`).
- **Scoped dependency injection** — a hierarchical `Injector` with singleton,
  lazy singleton and factory bindings; every module gets a private scope that
  falls back to the application scope.
- **Module middlewares** — applied to every route of a module (and its nested
  modules) without leaking to the rest of the app.
- **Lifecycle** — `exportedBinds`, `onBinds`, `onConfigureRoutes`, `onReady` and
  `onDispose` hooks, automatic disposal of `Disposable` dependencies.
- **`Result<T>`** — a sealed `Success`/`Failure` type with `when`, `fold`, `map`,
  `flatMap`, `getOrElse`, pattern matching and `Result.guard`.
- **`ResultHandler`** — one-liners for `2xx`/`4xx`/`5xx` JSON responses, mapping
  of any `ErrorApi` to its HTTP status, and safe `500`s for unknown errors.
- **`ErrorApi`** — ready-made exceptions for every common HTTP error status,
  with optional machine-readable `code` and `details`.
- **Pure Dart** — no Flutter dependency, no code generation, no reflection.

## Installation

```shell
dart pub add darto darto_module
```

or add it manually to your `pubspec.yaml`:

```yaml
dependencies:
  darto: ^1.2.0
  darto_module: ^0.1.0
```

`darto_module` supports `darto >=1.0.0 <2.0.0`; the examples below use
`app.serve(...)`, available since darto 1.2.0.

## Quick start

```dart
import 'package:darto/darto.dart';
import 'package:darto_module/darto_module.dart';

class HealthController {
  Response check(Context c) => ResultHandler.success.ok(c, {'status': 'up'});
}

class HealthModule extends DartoModule {
  @override
  void onBinds(Injector i) {
    i.registerLazySingleton(() => HealthController());
  }

  @override
  void onConfigureRoutes(Router router, Injector i) {
    final controller = i.get<HealthController>();
    router.get('/', [], controller.check);
  }
}

Future<void> main() async {
  final app = Darto();

  DartoModular.bootstrap(
    app,
    modules: [ModuleRoute('/health', HealthModule())],
  );

  await app.serve(port: 3000, onListen: () => print('Listening on :3000'));
}
```

```shell
$ curl localhost:3000/health
{"status":"up"}
```

A complete, runnable server with two modules, DI, `Result` and `ResultHandler`
lives in [`example/main.dart`](https://github.com/jhonathanqz/darto_module/blob/main/example/main.dart).

## Project structure

A suggested layout (one folder per feature module):

```text
bin/
  server.dart                 # creates Darto + DartoModular
lib/
  core/
    core_module.dart          # exportedBinds: database, config, clock...
  modules/
    users/
      users_module.dart       # binds, routes, middlewares
      users_controller.dart   # handlers: Context -> Response
      domain/
        get_user.dart         # use cases returning Result<T>
      data/
        user_repository.dart  # repositories returning Result<T>
    orders/
      orders_module.dart
      ...
```

## Usage

### Modules

A module extends `DartoModule` and implements `onConfigureRoutes`. Route paths
are relative to the path the module is mounted on.

```dart
class UsersModule extends DartoModule {
  @override
  void onBinds(Injector i) {
    i.registerLazySingleton<UserRepository>(() => PostgresUserRepository());
    i.registerFactory(() => UsersController(i.get<UserRepository>()));
  }

  @override
  void onConfigureRoutes(Router router, Injector i) {
    final controller = i.get<UsersController>();
    router.get('/', [], controller.list);
    router.post('/', [], controller.create);
    // darto matches routes in registration order: register
    // parametrized routes after the static ones.
    router.get('/:id', [], controller.findById);
  }
}
```

Mount modules with `DartoModular`:

```dart
final app = Darto();

final modular = DartoModular.bootstrap(
  app,
  binds: (i) => i.registerInstance(AppConfig.fromEnvironment()), // app-wide
  modules: [
    ModuleRoute('/users', UsersModule()),
    ModuleRoute('/orders', OrdersModule()),
    ModuleRoute('/', HomeModule()), // root module
  ],
);
```

or step by step:

```dart
final modular = DartoModular(app)
  ..useErrorHandler()
  ..module('/users', UsersModule())
  ..module('/orders', OrdersModule());
```

> The 0.0.1 entry point still works:
> `app.route('/users', UsersModule().init);`

### Nested modules

`modules` mounts child modules under the parent path. Children inherit the
parent's scope (they can resolve its dependencies) and middlewares.

```dart
class ApiModule extends DartoModule {
  @override
  List<ModuleRoute> get modules => [
        ModuleRoute('/users', UsersModule()),   // /api/v1/users
        ModuleRoute('/admin', AdminModule()),   // /api/v1/admin
      ];

  @override
  void onConfigureRoutes(Router router, Injector i) {
    router.get('/', [], (c) => ResultHandler.success.ok(c, {'version': 1}));
  }
}

DartoModular.bootstrap(app, modules: [ModuleRoute('/api/v1', ApiModule())]);
```

Nested modules are mounted **before** the parent's own routes, so their
routes take precedence over parametrized parent routes such as `/:id`.

### Dependency injection and scopes

`Injector` supports three lifetimes:

| Method | Lifetime |
| --- | --- |
| `registerSingleton<T>(() => ...)` | One instance, created immediately. |
| `registerInstance<T>(instance)` | One already-created instance. |
| `registerLazySingleton<T>(() => ...)` | One instance, created on first use. |
| `registerFactory<T>(() => ...)` | A new instance on every `get`. |

Resolve with `i.get<T>()`, `i<T>()` or `i.tryGet<T>()` (returns `null` when
missing). Missing types throw a `DependencyNotFoundException`.

Injectors form a tree:

```text
root injector            ← DartoModular(binds: ...) and every exportedBinds
├── UsersModule scope    ← UsersModule.onBinds
│   └── AdminModule scope← nested module, sees UsersModule + root
└── OrdersModule scope   ← cannot see UsersModule's binds
```

- **Module-scoped** dependencies go in `onBinds` and are private to the module
  (and its nested modules).
- **Shared/global** dependencies go in `DartoModular(binds: ...)` or in a
  module's `exportedBinds`, which registers them in the root injector.

Use `imports` to declare modules that only provide dependencies. Their
`exportedBinds` run **once per application**, however many modules import
them:

```dart
class DatabaseModule extends DartoModule {
  @override
  void exportedBinds(Injector i) {
    i.registerLazySingleton<Database>(
      () => Database.connect(i.get<AppConfig>().databaseUrl),
      dispose: (db) => db.close(),
    );
  }

  @override
  void onConfigureRoutes(Router router, Injector i) {} // no routes
}

class OrdersModule extends DartoModule {
  @override
  List<DartoModule> get imports => [DatabaseModule()];

  @override
  void onBinds(Injector i) {
    i.registerLazySingleton(() => OrderRepository(i.get<Database>()));
  }
  ...
}
```

In tests, override any dependency with `registerMock`:

```dart
modular.injector.registerMock<Database>(FakeDatabase());
```

### Module middlewares

`middlewares` run, in order, before the per-route middlewares of every route
of the module and of its nested modules. Other modules are not affected.

```dart
class AdminModule extends DartoModule {
  @override
  List<Middleware> get middlewares => [
        requireApiKey(injector.get<AppConfig>().adminKey),
      ];
  ...
}

Middleware requireApiKey(String key) => (Context c, Next next) async {
      if (c.req.header('x-api-key') != key) {
        // ResultHandler helpers also set the response on the context,
        // so a middleware can short-circuit by not calling next().
        ResultHandler.error.unauthorized(c, 'Invalid API key');
        return;
      }
      await next();
    };
```

Inside `onConfigureRoutes`, `router` is a `ModuleRouter`: `router.use(m)` adds
`m` to the routes registered **after** it in this module only (darto's own
`Router.use` registers an application-wide middleware). `router.group(...)`
and `router.route(...)` keep the module middlewares.

### Lifecycle and disposal

When a module is mounted:

1. `exportedBinds` of its `imports` (recursively) and of itself run in the root
   injector, once per application.
2. A module scope is created and `onBinds(scope)` runs.
3. Nested `modules` are mounted.
4. `middlewares` is read and `onConfigureRoutes(router, scope)` runs.
5. `onReady(scope)` runs.

`modular.dispose()` disposes modules in reverse order (children first): it
calls `onDispose(scope)`, then disposes the scope, which disposes every
created singleton that implements `Disposable` or was registered with a
`dispose:` callback. The root injector is disposed too when `DartoModular`
created it.

```dart
Future<void> main() async {
  final app = Darto();
  final modular = DartoModular.bootstrap(app, modules: [...]);

  // darto's default signal handling exits the process right after stopping,
  // so stop it yourself to get a chance to dispose.
  unawaited(ProcessSignal.sigint.watch().first.then((_) => app.stop()));
  await app.serve(port: 3000, shutdownSignals: false);
  await modular.dispose();
}
```

### Result in use cases and repositories

`Result<T>` is a sealed class: either `Success<T>` (with `data`) or `Failure<T>`
(with `message`, optional `error`, `stackTrace` and `params`).

```dart
class CompanyRepository {
  Future<Result<Company>> getById(String id) async {
    try {
      final row = await _db.findCompany(id);
      if (row == null) {
        return Result.failure(
          'Company not found',
          null,
          NotFoundApi('Company $id not found', code: 'COMPANY_NOT_FOUND'),
        );
      }
      return Result.success(Company.fromMap(row));
    } catch (error, stackTrace) {
      return Result.fromError(
        error,
        message: 'Failed to get company',
        stackTrace: stackTrace,
      );
    }
  }
}

// Result.guard does the try/catch for you:
final result = await Result.guard(() => api.fetchCompany(id));
```

Consume it with pattern matching or the functional helpers:

```dart
final result = await repository.getById(id);

switch (result) {
  case Success(:final data):
    print(data.name);
  case Failure(:final message, :final error):
    print('$message: $error');
}

final name = result.map((company) => company.name).getOrElse((_) => 'unknown');
final label = result.when(
  success: (company) => 'Found ${company.name}',
  failure: (failure) => failure.message,
);
if (result.isFailure) { ... }
```

| Member | Description |
| --- | --- |
| `Result.success(data)` / `Result.failure(message, [params, error, stackTrace])` | Create results. |
| `Result.fromError(error, {message, stackTrace, params})` | Failure from a caught error. |
| `Result.guard(() => ...)` | Runs a (async) function, catching errors as failures. |
| `isSuccess`, `isFailure` (`isError`) | Variant checks. |
| `data`, `errorMessage`, `error`, `stackTrace`, `params`, `exception` | Fields (`null` when not applicable). |
| `when`, `fold` | Handle both variants. |
| `map`, `flatMap` | Transform / chain successes; failures pass through. |
| `getOrNull`, `getOrElse`, `getOrThrow` | Extract the value. |

### ResultHandler: success and error responses

Every helper builds a darto `Response`, sets it on the `Context` and returns it,
so handlers just `return` it:

```dart
class UsersController {
  UsersController(this._getUser, this._createUser);

  final GetUser _getUser;
  final CreateUser _createUser;

  // Result -> Response: Success → 200 + data, Failure with an ErrorApi → its
  // status, any other Failure → 400 (configurable).
  Future<Response> findById(Context c) async =>
      ResultHandler.fromResult(c, await _getUser(c.req.param('id')!));

  Future<Response> create(Context c) async {
    final body = await c.req.json<Map<String, dynamic>>();
    final user = (await _createUser(body)).getOrThrow();
    return ResultHandler.success.created(c, user.toJson(), '/users/${user.id}');
  }

  Response forbidden(Context c) =>
      ResultHandler.error.forbidden(c, 'Admins only', 'ADMIN_ONLY');
}
```

`fromResult` options: `successStatus` (default `200`), `failureStatus`
(default `400`, used when the failure has no `ErrorApi`) and `toJson` to
transform the data.

### Custom errors

Extend a built-in error (or `ErrorApi`) for domain-specific errors. The status
code comes from the parent class:

```dart
class UserNotFoundApi extends NotFoundApi {
  UserNotFoundApi(String id)
      : super('User $id not found', code: 'USER_NOT_FOUND', details: {'id': id});
}

class InsufficientFundsApi extends ErrorApi {
  InsufficientFundsApi(super.message, {super.details})
      : super(statusCode: 402, code: 'INSUFFICIENT_FUNDS');
}

// For one-off statuses:
throw HttpErrorApi(451, 'Unavailable in your country');
```

### Global error handling

`DartoModular.bootstrap` (or `modular.useErrorHandler()`) installs:

- `app.onError(ResultHandler.onError)` — any exception thrown by a handler or
  middleware is answered by `ResultHandler.errorHandler`;
- `app.notFound(ResultHandler.routeNotFound)` — unknown routes get the standard
  `404` body.

So handlers can simply throw:

```dart
router.get('/:id', [], (c) async {
  final user = await repository.find(c.req.param('id')!);
  if (user == null) throw UserNotFoundApi(c.req.param('id')!);
  return ResultHandler.success.ok(c, user);
});
```

`errorHandler` maps every `ErrorApi` to its `statusCode` and body (adding
`Retry-After` for `TooManyRequestsApi`/`ServiceUnavailableApi` with a
`retryAfter`). Any other exception becomes a generic
`500 Internal Server Error` — its message is **never** sent to the client.
It is reported to `ResultHandler.onUnhandledError` instead (prints to `stderr`
by default):

```dart
ResultHandler.onUnhandledError = (error, stackTrace) {
  logger.severe('Unhandled error', error, stackTrace);
};
```

Without `DartoModular`, register the handlers yourself:

```dart
app.onError(ResultHandler.onError);
app.notFound(ResultHandler.routeNotFound);
```

or call `ResultHandler.errorHandler(c, error, stackTrace)` from your own
`try/catch`.

## API reference

### ResultHandler.success

All methods take the darto `Context` first and return a `Response`. Bodies are
JSON-encoded (maps, lists, primitives, and objects with `toJson()`).

| Method | Status | Body |
| --- | --- | --- |
| `ok(c, [body])` | 200 | `body` (`{}` if omitted) |
| `emptyOk(c)` | 200 | empty |
| `created(c, [body, location])` | 201 | `body`, `Location` header when given |
| `accepted(c, [body])` | 202 | `body` |
| `noContent(c)` | 204 | empty |
| `partialContent(c, body)` | 206 | `body` |
| `alreadyReported(c, [body])` | 208 | `body` |
| `json(c, body, [status])` | any | `body` (empty when `null`) |

### ResultHandler.error

All methods take `(Context c, [Object? message, String? code])` unless noted
and return a `Response` with the [error body](#error-body). `message` defaults
to the reason phrase; a non-`String` message is sent as `details`.

| Method | Status |
| --- | --- |
| `badRequest` | 400 |
| `unauthorized` | 401 |
| `forbidden` | 403 |
| `notFound` | 404 |
| `methodNotAllowed` | 405 |
| `notAcceptable` | 406 |
| `conflict`, `alreadyExists` | 409 |
| `gone` | 410 |
| `lengthRequired` | 411 |
| `preconditionFailed` | 412 |
| `payloadTooLarge` | 413 |
| `unsupportedMediaType` | 415 |
| `expectationFailed` | 417 |
| `unprocessableEntity(c, [message, code, details])` | 422 |
| `preconditionRequired` | 428 |
| `tooManyRequests(c, [message, retryAfter])` | 429 |
| `internalServerError` | 500 |
| `notImplemented` | 501 |
| `badGateway` | 502 |
| `serviceUnavailable(c, [message, retryAfter])` | 503 |
| `gatewayTimeout` | 504 |
| `status(c, statusCode, [message, code, details, headers])` | any |
| `fromError(c, errorApi)` | `errorApi.statusCode` |

Other `ResultHandler` members:

| Member | Description |
| --- | --- |
| `errorHandler(c, error, [stackTrace])` | Maps any error to a response (see [Global error handling](#global-error-handling)). |
| `onError` | `ErrorHandler` for `app.onError`. |
| `routeNotFound` | `Handler` for `app.notFound`. |
| `fromResult(c, result, {successStatus, failureStatus, toJson})` | `Result` → `Response`. |
| `onUnhandledError` | Callback for non-`ErrorApi` errors. |

### ErrorApi classes

Every class takes `(String message, {String? code, Object? details})`.

| Class | Status |
| --- | --- |
| `BadRequestApi` | 400 |
| `UnauthorizedApi` | 401 |
| `ForbiddenApi` | 403 |
| `NotFoundApi` | 404 |
| `MethodNotAllowedApi` | 405 |
| `ConflictApi` | 409 |
| `AlreadyExistsApi` (extends `ConflictApi`) | 409 |
| `GoneApi` | 410 |
| `LengthRequiredApi` | 411 |
| `PreconditionFailedApi` | 412 |
| `UnsupportedMediaTypeApi` | 415 |
| `UnprocessableEntityApi` | 422 |
| `PreconditionRequiredApi` | 428 |
| `TooManyRequestsApi` (+ `retryAfter`) | 429 |
| `InternalServerErrorApi` | 500 |
| `NotImplementedApi` | 501 |
| `BadGatewayApi` | 502 |
| `ServiceUnavailableApi` (+ `retryAfter`) | 503 |
| `GatewayTimeoutApi` | 504 |
| `HttpErrorApi(statusCode, message)` | any |

Deprecated (still working): `UnAuthorizedApi` → `UnauthorizedApi`,
`PreconditionApi` → `PreconditionFailedApi`, `ExceptionApi` (400) →
`BadRequestApi`, `UpdateRecognitionApi` (400), `UpdatePasswordNotFoundApi`
(404), `NotCreatedApi` (404).

### Error body

Every error response produced by this package has the same shape
(`code` and `details` only when set):

```json
{
  "statusCode": 422,
  "error": "Unprocessable Entity",
  "message": "Invalid user",
  "code": "VALIDATION_ERROR",
  "details": { "name": "must be a non-empty string" }
}
```

## Migrating from 0.0.1 to 0.1.0

0.1.0 targets **darto 1.x**, whose handlers changed from
`(Request req, Response res)` to `Response Function(Context c)`.

1. **Update dependencies**

   ```yaml
   dependencies:
     darto: ^1.2.0
     darto_module: ^0.1.0
   ```

   `darto_module` is now pure Dart: you no longer need the Flutter SDK, and
   `injectfy` is no longer a (transitive) dependency.

2. **Routes and handlers** — darto 1.x routes take a middleware list and a
   handler that returns a `Response`; `ResultHandler` helpers now take the
   `Context` and return the `Response`:

   ```dart
   // 0.0.1
   router.get('/', controller.healthCheck);
   void healthCheck(Request req, Response res) {
     ResultHandler.success.ok(res, {'status': 'up'});
   }

   // 0.1.0
   router.get('/', [], controller.healthCheck);
   Response healthCheck(Context c) {
     return ResultHandler.success.ok(c, {'status': 'up'});
   }
   ```

3. **Mounting modules**

   ```dart
   // 0.0.1
   app.use('/health-check', HealthModule().init);

   // 0.1.0 (recommended)
   DartoModular.bootstrap(app, modules: [
     ModuleRoute('/health-check', HealthModule()),
   ]);

   // 0.1.0 (minimal change)
   app.route('/health-check', HealthModule().init);
   ```

4. **Dependency injection**
   - `i.get<T>()` now works (it did not compile in 0.0.1) and `i<T>()` still
     works.
   - `registerFactory` now creates a new instance per lookup; use
     `registerLazySingleton` where you relied on the injectfy caching.
   - `onBinds` registers into a module scope. Move dependencies that other
     modules or code outside modules need to `exportedBinds` or
     `DartoModular(binds: ...)`.

5. **Errors**
   - `ResultHandler.errorHanlder(res, e)` → `ResultHandler.errorHandler(c, e)`
     (the old name is deprecated but still works).
   - Error bodies now use the [standard format](#error-body). Update clients
     that parsed the old body.
   - Replace deprecated errors: `UnAuthorizedApi` → `UnauthorizedApi`,
     `PreconditionApi` → `PreconditionFailedApi`, `ExceptionApi` →
     `BadRequestApi`; move `UpdateRecognitionApi`, `UpdatePasswordNotFoundApi`
     and `NotCreatedApi` to your own app (extending the right status class).
   - Custom `ErrorApi` subclasses without a status answer `500`; pass one with
     `super(statusCode: ...)` or extend a status class.

6. **Result** — `Result.success` / `Result.failure` are unchanged. To attach a
   caught error use `Result.failure(message, null, error, stackTrace)` or
   `Result.fromError(error, message: ...)` (the 0.0.1 README passed the error as
   `params`, which failed at runtime). Replace the unnamed `Result(...)`
   constructor (deprecated) with the named ones.

## Contributing

Contributions are welcome!

1. Open an [issue](https://github.com/jhonathanqz/darto_module/issues) to
   discuss bugs or ideas.
2. Fork the repository and create a branch.
3. Make sure everything passes:

   ```shell
   dart pub get
   dart format .
   dart analyze
   dart test
   ```

4. Add tests and update `CHANGELOG.md` and this README when relevant.
5. Open a pull request.

## License

Released under the [MIT License](https://github.com/jhonathanqz/darto_module/blob/main/LICENSE).

---

<div align="left">
  <table>
  <tr>
  Made with:
    <td align="center"><a href="https://github.com/jhonathanqz"><img src="https://avatars.githubusercontent.com/u/74057391?s=96&v=4" width="100px;" alt=""/><br /><sub><b>Jhonathan Queiroz</b></sub></a><br /> <a href="https://github.com/jhonathanqz" title="Autor"></a></td>
  </tr>

</table>

</div>

&#xa0;

<a href="#top">Back to top</a>
