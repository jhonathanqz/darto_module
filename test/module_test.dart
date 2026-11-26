// ignore_for_file: deprecated_member_use_from_same_package

import 'package:darto/darto.dart';
import 'package:darto_module/darto_module.dart';
import 'package:test/test.dart';

import 'support/test_server.dart';

final events = <String>[];

/// Adds `x-trace: <name>` (appending to any previous value) to the request
/// state and records the call.
Middleware trace(String name) => (Context c, Next next) async {
      final previous = c.req.get('trace') as String?;
      c.set('trace', previous == null ? name : '$previous,$name');
      await next();
    };

Response echoTrace(Context c) =>
    ResultHandler.success.ok(c, {'trace': c.req.get('trace')});

class Clock {
  static int instances = 0;
  Clock() {
    instances++;
  }
}

class Greeter implements Disposable {
  Greeter(this.greeting);
  final String greeting;
  bool disposed = false;

  @override
  void dispose() {
    disposed = true;
    events.add('Greeter.dispose');
  }
}

class CoreModule extends DartoModule {
  @override
  void exportedBinds(Injector i) {
    events.add('CoreModule.exportedBinds');
    i.registerLazySingleton(() => Clock());
  }

  @override
  void onConfigureRoutes(Router router, Injector i) {}
}

class AdminModule extends DartoModule {
  @override
  List<Middleware> get middlewares => [trace('admin')];

  @override
  void onBinds(Injector i) => events.add('AdminModule.onBinds');

  @override
  void onConfigureRoutes(Router router, Injector i) {
    router.get('/', [trace('route')], echoTrace);
    // Resolved from the parent (UsersModule) scope.
    router.get(
      '/greeting',
      [],
      (c) => ResultHandler.success.ok(c, {
        'greeting': i.get<Greeter>().greeting,
      }),
    );
  }

  @override
  void onDispose(Injector i) => events.add('AdminModule.onDispose');
}

class UsersModule extends DartoModule {
  @override
  List<DartoModule> get imports => [CoreModule()];

  @override
  List<ModuleRoute> get modules => [ModuleRoute('/admin', AdminModule())];

  @override
  List<Middleware> get middlewares => [trace('users')];

  @override
  void onBinds(Injector i) {
    events.add('UsersModule.onBinds');
    i.registerLazySingleton(() => Greeter('hello'));
  }

  @override
  void onConfigureRoutes(Router router, Injector i) {
    events.add('UsersModule.onConfigureRoutes');
    router.get('/', [], echoTrace);
    router.get('/boom/now', [], (c) => throw NotFoundApi('nothing here'));

    router.use(trace('late'));
    router.get('/late/route', [], echoTrace);

    router.group('/grouped').get('/x', [trace('g')], echoTrace);
    router.route('/chained').get([trace('chain')], echoTrace);
    router.route('/built', (r) => r.get('/y', [], echoTrace));
    // Parametrized routes last: darto matches in registration order.
    router.get('/:id', [],
        (c) => ResultHandler.success.ok(c, {'id': c.req.param('id')}));
  }

  @override
  void onReady(Injector i) => events.add('UsersModule.onReady');

  @override
  void onDispose(Injector i) => events.add('UsersModule.onDispose');
}

class OrdersModule extends DartoModule {
  @override
  List<DartoModule> get imports => [CoreModule()];

  @override
  void onConfigureRoutes(Router router, Injector i) {
    router.get('/', [], (c) {
      return ResultHandler.success.ok(c, {
        'trace': c.req.get('trace'),
        'hasGreeter': i.isRegistered<Greeter>(),
        'hasClock': i.isRegistered<Clock>(),
      });
    });
  }
}

class RootModule extends DartoModule {
  @override
  void onConfigureRoutes(Router router, Injector i) {
    router.get('/', [], (c) => ResultHandler.success.ok(c, {'root': true}));
  }
}

class LegacyModule extends DartoModule {
  @override
  void onBinds(Injector i) =>
      i.registerFactory<String>(() => 'legacy-${i.hashCode}');

  @override
  void onConfigureRoutes(Router router, Injector i) {
    router.get(
        '/', [], (c) => ResultHandler.success.ok(c, {'v': i.get<String>()}));
  }
}

void main() {
  group('DartoModular', () {
    late TestServer server;
    late DartoModular modular;
    late UsersModule users;

    setUpAll(() async {
      events.clear();
      Clock.instances = 0;
      users = UsersModule();
      final app = Darto();
      modular = DartoModular.bootstrap(
        app,
        binds: (i) => i.registerInstance<int>(42),
        modules: [
          ModuleRoute('/users', users),
          ModuleRoute('/orders', OrdersModule()),
          ModuleRoute('/', RootModule()),
        ],
      );
      server = await TestServer.start(app);
    });

    tearDownAll(() => server.close());

    test('runs the lifecycle in order and exports binds once', () {
      expect(events, [
        'CoreModule.exportedBinds',
        'UsersModule.onBinds',
        'AdminModule.onBinds',
        'UsersModule.onConfigureRoutes',
        'UsersModule.onReady',
      ]);
      expect(modular.mounted.map((m) => m.path), ['/users', '/orders', '/']);
    });

    test('mounts module routes under their prefix', () async {
      final r = await server.get('/users');
      expect(r.statusCode, 200);
      expect(r.json, {'trace': 'users'});
      expect((await server.get('/users/7')).json, {'id': '7'});
      expect((await server.get('/')).json, {'root': true});
    });

    test('mounts nested modules with inherited middlewares', () async {
      final r = await server.get('/users/admin');
      expect(r.statusCode, 200);
      expect(r.json, {'trace': 'users,admin,route'});
    });

    test('nested modules resolve dependencies from the parent scope', () async {
      final r = await server.get('/users/admin/greeting');
      expect(r.json, {'greeting': 'hello'});
    });

    test('module middlewares and scopes do not leak to other modules',
        () async {
      final r = await server.get('/orders');
      expect(r.json, {'trace': null, 'hasGreeter': false, 'hasClock': true});
    });

    test('router.use only affects later routes of the module', () async {
      expect((await server.get('/users/late/route')).json, {
        'trace': 'users,late',
      });
    });

    test('group and route keep the module middlewares', () async {
      expect((await server.get('/users/grouped/x')).json, {
        'trace': 'users,late,g',
      });
      expect((await server.get('/users/chained')).json, {
        'trace': 'users,late,chain',
      });
      expect((await server.get('/users/built/y')).json, {
        'trace': 'users,late',
      });
    });

    test('installs the error and not-found handlers', () async {
      final boom = await server.get('/users/boom/now');
      expect(boom.statusCode, 404);
      expect(boom.jsonMap['message'], 'nothing here');
      final missing = await server.get('/nope/nope');
      expect(missing.statusCode, 404);
      expect(missing.jsonMap['error'], 'Not Found');
    });

    test('global binds and exported binds live in the root injector', () {
      expect(modular.injector.get<int>(), 42);
      expect(modular.injector.isRegistered<Clock>(local: true), isTrue);
      expect(modular.injector.isRegistered<Greeter>(), isFalse);
      expect(users.injector.get<Greeter>().greeting, 'hello');
      expect(users.injector.parent, same(modular.injector));
      expect(users.scopes, hasLength(1));
    });

    test('dispose disposes modules (children first) and the injector',
        () async {
      final greeter = users.injector.get<Greeter>();
      final root = modular.injector;
      events.clear();
      await modular.dispose();
      expect(events, [
        'AdminModule.onDispose',
        'UsersModule.onDispose',
        'Greeter.dispose',
      ]);
      expect(greeter.disposed, isTrue);
      expect(root.isDisposed, isTrue);
      expect(users.scopes, isEmpty);
      expect(() => users.injector, throwsStateError);
    });
  });

  group('injector option', () {
    test('a provided injector is used as root and not disposed', () async {
      final root = Injector(name: 'mine');
      final modular = DartoModular(Darto(), injector: root)
        ..module('/x', RootModule());
      expect(modular.injector, same(root));
      await modular.dispose();
      expect(root.isDisposed, isFalse);
    });
  });

  group('legacy init', () {
    late TestServer server;

    setUpAll(() async {
      await Injector.instance.reset();
      final app = Darto()..route('/legacy', LegacyModule().init);
      server = await TestServer.start(app);
    });

    tearDownAll(() async {
      await server.close();
      await Injector.instance.reset();
    });

    test('mounts the module using the global injector as parent', () async {
      final r = await server.get('/legacy');
      expect(r.statusCode, 200);
      expect(r.jsonMap['v'], startsWith('legacy-'));
      // Module binds are scoped, not global.
      expect(Injector.instance.isRegistered<String>(), isFalse);
    });

    test('deprecated binds() registers in the global injector', () {
      LegacyModule().binds();
      expect(inject.isRegistered<String>(), isTrue);
    });
  });
}
