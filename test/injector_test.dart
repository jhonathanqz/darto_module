import 'package:darto_module/darto_module.dart';
import 'package:test/test.dart';

class Counter {
  Counter() {
    created++;
  }
  static int created = 0;
}

class Resource implements Disposable {
  bool disposed = false;

  @override
  void dispose() => disposed = true;
}

void main() {
  late Injector i;

  setUp(() {
    i = Injector(name: 'test');
    Counter.created = 0;
  });

  test('registerSingleton creates the instance eagerly', () {
    i.registerSingleton(() => Counter());
    expect(Counter.created, 1);
    expect(i.get<Counter>(), same(i.get<Counter>()));
    expect(Counter.created, 1);
  });

  test('registerLazySingleton creates the instance on first use', () {
    i.registerLazySingleton(() => Counter());
    expect(Counter.created, 0);
    expect(i.get<Counter>(), same(i<Counter>()));
    expect(Counter.created, 1);
  });

  test('registerFactory creates a new instance every time', () {
    i.registerFactory(() => Counter());
    expect(i.get<Counter>(), isNot(same(i.get<Counter>())));
    expect(Counter.created, 2);
  });

  test('registerInstance, registerMock and tryGet', () {
    final a = Counter();
    i.registerInstance(a);
    expect(i.get<Counter>(), same(a));
    final b = Counter();
    i.registerMock(b);
    expect(i.get<Counter>(), same(b));
    expect(i.tryGet<String>(), isNull);
  });

  test('missing dependencies throw DependencyNotFoundException', () {
    expect(
      () => i.get<Counter>(),
      throwsA(isA<DependencyNotFoundException>()
          .having((e) => e.type, 'type', Counter)),
    );
  });

  test('scopes fall back to their parent but stay private', () {
    i.registerLazySingleton(() => Counter());
    final scope = i.createScope(name: 'child');
    scope.registerInstance('scoped');
    expect(scope.get<Counter>(), same(i.get<Counter>()));
    expect(scope.get<String>(), 'scoped');
    expect(i.isRegistered<String>(), isFalse);
    expect(scope.isRegistered<Counter>(), isTrue);
    expect(scope.isRegistered<Counter>(local: true), isFalse);
    expect(scope.root, same(i));
    expect(scope.parent, same(i));
  });

  test('dispose disposes instances, scopes and custom disposers', () async {
    final resource = Resource();
    final disposedViaCallback = <String>[];
    i.registerInstance(resource);
    final scope = i.createScope();
    scope.registerLazySingleton(
      () => 'value',
      dispose: disposedViaCallback.add,
    );
    scope.get<String>();
    await i.dispose();
    expect(resource.disposed, isTrue);
    expect(disposedViaCallback, ['value']);
    expect(i.isDisposed, isTrue);
    expect(scope.isDisposed, isTrue);
    expect(i.isRegistered<Resource>(), isFalse);
    expect(() => i.createScope(), throwsStateError);
  });

  test('lazy singletons that were never created are not disposed', () async {
    var disposed = false;
    i.registerLazySingleton(() => Resource(), dispose: (_) => disposed = true);
    await i.dispose();
    expect(disposed, isFalse);
  });

  test('unregister removes and disposes the binding', () async {
    final resource = Resource();
    i.registerInstance(resource);
    await i.unregister<Resource>();
    expect(resource.disposed, isTrue);
    expect(i.isRegistered<Resource>(), isFalse);
  });

  test('reset makes the injector usable again', () async {
    i.registerInstance(1);
    await i.reset();
    expect(i.isRegistered<int>(), isFalse);
    i.registerInstance(2);
    expect(i.get<int>(), 2);
  });

  test('once runs an action only once per key', () {
    var runs = 0;
    expect(i.once('k', () => runs++), isTrue);
    expect(i.once('k', () => runs++), isFalse);
    expect(runs, 1);
  });

  test('Injector.instance is a shared global injector', () {
    expect(Injector.instance, same(Injector.I));
    expect(inject, same(Injector.instance));
  });
}
