// A runnable darto server built with darto_module.
//
//   dart run example/main.dart
//
//   curl localhost:3000/health
//   curl localhost:3000/users
//   curl localhost:3000/users/1
//   curl localhost:3000/users/42                      # 404 (NotFoundApi)
//   curl -X POST localhost:3000/users -d '{"name":"Grace"}'   # 401 (no key)
//   curl -X POST localhost:3000/users -H 'x-api-key: secret' \
//        -H 'content-type: application/json' -d '{"name":""}'      # 422
//   curl -X POST localhost:3000/users -H 'x-api-key: secret' \
//        -H 'content-type: application/json' -d '{"name":"Grace"}' # 201
import 'dart:async';
import 'dart:io';

import 'package:darto/darto.dart';
import 'package:darto_module/darto_module.dart';

Future<void> main() async {
  final port = int.tryParse(Platform.environment['PORT'] ?? '') ?? 3000;
  final app = Darto();

  final modular = DartoModular.bootstrap(
    app,
    // Application-wide dependencies, visible to every module.
    binds: (i) => i.registerInstance<AppConfig>(AppConfig(apiKey: 'secret')),
    modules: [
      ModuleRoute('/health', HealthModule()),
      ModuleRoute('/users', UsersModule()),
    ],
  );

  // Stop gracefully on Ctrl+C, then dispose modules and dependencies.
  // (darto's own signal handling exits the process right after stopping,
  // which would skip `modular.dispose()`.)
  unawaited(ProcessSignal.sigint.watch().first.then((_) => app.stop()));

  await app.serve(
    port: port,
    shutdownSignals: false,
    onListen: () => print('Server running on http://localhost:$port'),
  );
  await modular.dispose();
  print('Bye!');
}

// ── Shared ──────────────────────────────────────────────────────────────────

class AppConfig {
  AppConfig({required this.apiKey});

  final String apiKey;
}

/// A clock shared with every module that imports [CoreModule].
class Clock {
  DateTime now() => DateTime.now().toUtc();
}

/// A module that only provides dependencies (no routes).
class CoreModule extends DartoModule {
  @override
  void exportedBinds(Injector i) => i.registerLazySingleton(() => Clock());

  @override
  void onConfigureRoutes(Router router, Injector i) {}
}

// ── Health module ───────────────────────────────────────────────────────────

class HealthModule extends DartoModule {
  @override
  List<DartoModule> get imports => [CoreModule()];

  @override
  void onConfigureRoutes(Router router, Injector i) {
    final clock = i.get<Clock>();
    router.get(
      '/',
      [],
      (c) => ResultHandler.success.ok(c, {
        'status': 'up',
        'time': clock.now().toIso8601String(),
      }),
    );
  }
}

// ── Users module ────────────────────────────────────────────────────────────

class User {
  User(this.id, this.name);

  final int id;
  final String name;

  Map<String, Object?> toJson() => {'id': id, 'name': name};
}

abstract interface class UserRepository {
  Future<User?> findById(int id);
  Future<List<User>> findAll();
  Future<User> create(String name);
}

class InMemoryUserRepository implements UserRepository, Disposable {
  final Map<int, User> _users = {1: User(1, 'Ada'), 2: User(2, 'Linus')};

  @override
  Future<User?> findById(int id) async => _users[id];

  @override
  Future<List<User>> findAll() async => _users.values.toList();

  @override
  Future<User> create(String name) async {
    final user = User(_users.length + 1, name);
    _users[user.id] = user;
    return user;
  }

  @override
  void dispose() => _users.clear();
}

/// A use case returning a [Result] instead of throwing.
class GetUser {
  GetUser(this._repository);

  final UserRepository _repository;

  Future<Result<User>> call(int id) async {
    final user = await _repository.findById(id);
    if (user == null) {
      return Result.failure(
        'User $id not found',
        null,
        NotFoundApi('User $id not found', code: 'USER_NOT_FOUND'),
      );
    }
    return Result.success(user);
  }
}

class UserController {
  UserController(this._repository, this._getUser);

  final UserRepository _repository;
  final GetUser _getUser;

  Future<Response> list(Context c) async {
    final users = await _repository.findAll();
    return ResultHandler.success.ok(c, users);
  }

  Future<Response> findById(Context c) async {
    final id = c.req.paramInt('id');
    if (id == null) {
      throw BadRequestApi('id must be an integer', code: 'INVALID_ID');
    }
    return ResultHandler.fromResult(c, await _getUser(id));
  }

  Future<Response> create(Context c) async {
    final body = await c.req.json<Map<String, dynamic>>();
    final name = body['name'];
    if (name is! String || name.trim().isEmpty) {
      // Thrown errors are answered by ResultHandler.onError.
      throw UnprocessableEntityApi(
        'Invalid user',
        code: 'VALIDATION_ERROR',
        details: {'name': 'must be a non-empty string'},
      );
    }
    final user = await _repository.create(name.trim());
    return ResultHandler.success.created(c, user, '/users/${user.id}');
  }
}

/// Requires the `x-api-key` header on write routes.
Middleware apiKey(String expected) => (Context c, Next next) async {
      if (c.req.method != 'GET' && c.req.header('x-api-key') != expected) {
        ResultHandler.error.unauthorized(c, 'Missing or invalid API key');
        return;
      }
      await next();
    };

class UsersModule extends DartoModule {
  @override
  List<Middleware> get middlewares => [
        // Resolved from the module scope (falls back to the root injector).
        apiKey(injector.get<AppConfig>().apiKey),
      ];

  @override
  void onBinds(Injector i) {
    i.registerLazySingleton<UserRepository>(() => InMemoryUserRepository());
    i.registerFactory(() => GetUser(i.get<UserRepository>()));
    i.registerFactory(
      () => UserController(i.get<UserRepository>(), i.get<GetUser>()),
    );
  }

  @override
  void onConfigureRoutes(Router router, Injector i) {
    final controller = i.get<UserController>();
    router.get('/', [], controller.list);
    router.get('/:id', [], controller.findById);
    router.post('/', [], controller.create);
  }

  @override
  void onDispose(Injector i) => print('UsersModule disposed');
}
