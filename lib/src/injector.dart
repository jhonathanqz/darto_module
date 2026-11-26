import 'dart:async';

/// Signature of a callback that releases the resources held by [instance].
typedef DisposeCallback<T> = FutureOr<void> Function(T instance);

/// Implemented by dependencies that hold resources (connections, files,
/// timers, ...) and need to be released when their [Injector] is disposed.
///
/// Instances created by an [Injector] that implement [Disposable] have
/// [dispose] called automatically by [Injector.dispose], unless an explicit
/// `dispose` callback was given at registration time.
abstract interface class Disposable {
  /// Releases the resources held by this object.
  FutureOr<void> dispose();
}

/// Thrown by [Injector.get] when no binding is registered for a type in the
/// injector or in any of its parents.
class DependencyNotFoundException implements Exception {
  /// Creates the exception for the missing [type].
  DependencyNotFoundException(this.type, [this.scope]);

  /// The type that could not be resolved.
  final Type type;

  /// Debug name of the injector where the lookup started, if any.
  final String? scope;

  @override
  String toString() => 'DependencyNotFoundException: no binding registered '
      'for type $type${scope == null ? '' : ' (looked up from scope "$scope")'}'
      '. Register it in onBinds/exportedBinds before resolving it.';
}

enum _Lifetime { singleton, lazySingleton, factory }

class _Binding<T> {
  _Binding(this.lifetime, this.create, this.disposer);

  final _Lifetime lifetime;
  final T Function()? create;
  final DisposeCallback<T>? disposer;
  T? instance;
  bool hasInstance = false;

  T resolve() {
    switch (lifetime) {
      case _Lifetime.factory:
        return create!();
      case _Lifetime.singleton:
      case _Lifetime.lazySingleton:
        if (!hasInstance) {
          instance = create!();
          hasInstance = true;
        }
        return instance as T;
    }
  }

  Future<void> dispose() async {
    if (!hasInstance) return;
    final value = instance as T;
    instance = null;
    hasInstance = false;
    final disposer = this.disposer;
    if (disposer != null) {
      await disposer(value);
    } else if (value is Disposable) {
      await value.dispose();
    }
  }
}

/// A small, hierarchical dependency injection container.
///
/// Bindings are registered by type with one of three lifetimes:
///
/// * [registerSingleton] / [registerInstance] — one instance, created eagerly.
/// * [registerLazySingleton] — one instance, created on first use.
/// * [registerFactory] — a new instance on every [get].
///
/// Injectors form a tree: [createScope] returns a child injector whose
/// lookups fall back to its parent. `darto_module` gives every mounted
/// [DartoModule] its own scope, so module binds stay private to the module
/// while binds registered in the root injector are shared application-wide.
///
/// ```dart
/// final root = Injector();
/// root.registerLazySingleton<Database>(() => Database.connect());
///
/// final users = root.createScope(name: 'users');
/// users.registerFactory(() => UserRepository(users.get<Database>()));
///
/// users.get<UserRepository>(); // resolved from the "users" scope
/// root.isRegistered<UserRepository>(); // false
/// ```
class Injector {
  /// Creates a new root injector.
  ///
  /// [name] is only used in error messages and [toString].
  Injector({String? name}) : this._(null, name);

  Injector._(this.parent, this.name);

  static final Injector _instance = Injector(name: 'global');

  /// The process-wide global injector.
  ///
  /// Used as the parent scope of modules mounted through the legacy
  /// [DartoModule.init] entry point.
  static Injector get instance => _instance;

  /// Short alias for [instance].
  static Injector get I => _instance;

  /// The parent injector, or `null` for a root injector.
  final Injector? parent;

  /// Optional debug name of this injector.
  final String? name;

  final Map<Type, _Binding<Object?>> _bindings = {};
  final List<Injector> _children = [];
  final Set<Object> _onceKeys = {};
  bool _disposed = false;

  /// The topmost injector of this injector's tree.
  Injector get root {
    var current = this;
    while (current.parent != null) {
      current = current.parent!;
    }
    return current;
  }

  /// Whether [dispose] has been called on this injector.
  bool get isDisposed => _disposed;

  /// Creates a child injector whose lookups fall back to this injector.
  Injector createScope({String? name}) {
    _ensureNotDisposed();
    final child = Injector._(this, name);
    _children.add(child);
    return child;
  }

  /// Registers a singleton for [T], created immediately by calling [create].
  ///
  /// Re-registering a type replaces the previous binding in this injector.
  /// [dispose] is called when this injector is disposed; when omitted and the
  /// instance implements [Disposable], its `dispose` method is used.
  void registerSingleton<T>(T Function() create,
      {DisposeCallback<T>? dispose}) {
    final binding = _put<T>(_Lifetime.singleton, create, dispose);
    binding.resolve();
  }

  /// Registers an already created [instance] as a singleton for [T].
  void registerInstance<T>(T instance, {DisposeCallback<T>? dispose}) {
    registerSingleton<T>(() => instance, dispose: dispose);
  }

  /// Registers a singleton for [T] that is created by [create] the first time
  /// it is requested.
  void registerLazySingleton<T>(
    T Function() create, {
    DisposeCallback<T>? dispose,
  }) {
    _put<T>(_Lifetime.lazySingleton, create, dispose);
  }

  /// Registers a factory for [T]: [create] is called on every [get], so each
  /// lookup returns a new instance.
  ///
  /// Factory instances are not tracked and therefore never disposed by the
  /// injector.
  void registerFactory<T>(T Function() create) {
    _put<T>(_Lifetime.factory, create, null);
  }

  /// Replaces any binding for [T] in this injector with [mock].
  ///
  /// Handy in tests to override a real implementation.
  void registerMock<T>(T mock) {
    _bindings.remove(T);
    registerInstance<T>(mock);
  }

  /// Returns the instance bound to [T], searching this injector and then its
  /// parents.
  ///
  /// Throws a [DependencyNotFoundException] when [T] is not registered.
  T get<T>() {
    final binding = _lookup(T);
    if (binding == null) throw DependencyNotFoundException(T, name);
    return binding.resolve() as T;
  }

  /// Same as [get], allowing the injector to be invoked as a function:
  /// `final repo = i<UserRepository>();`.
  T call<T>() => get<T>();

  /// Returns the instance bound to [T], or `null` when it is not registered.
  T? tryGet<T>() {
    final binding = _lookup(T);
    return binding == null ? null : binding.resolve() as T;
  }

  /// Whether [T] can be resolved from this injector.
  ///
  /// When [local] is `true` only this injector is inspected, ignoring parents.
  bool isRegistered<T>({bool local = false}) =>
      local ? _bindings.containsKey(T) : _lookup(T) != null;

  /// Removes the binding for [T] from this injector, disposing its instance.
  Future<void> unregister<T>() async {
    final binding = _bindings.remove(T);
    await binding?.dispose();
  }

  /// Runs [action] only the first time [key] is passed to this injector
  /// (until it is disposed or reset). Returns whether [action] ran.
  ///
  /// [DartoModule] uses it to register `exportedBinds` once per root
  /// injector.
  bool once(Object key, void Function() action) {
    if (!_onceKeys.add(key)) return false;
    action();
    return true;
  }

  /// Disposes every child scope and every instance created by this injector,
  /// in reverse registration order, then removes all bindings.
  ///
  /// A disposed injector cannot create new scopes. Disposing an injector
  /// twice is a no-op.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    for (final child in _children.reversed.toList()) {
      await child.dispose();
    }
    _children.clear();
    for (final binding in _bindings.values.toList().reversed) {
      await binding.dispose();
    }
    _bindings.clear();
    _onceKeys.clear();
    parent?._children.remove(this);
  }

  /// Disposes all bindings and child scopes and makes this injector usable
  /// again. Mostly useful for the global [instance] in tests.
  Future<void> reset() async {
    await dispose();
    _disposed = false;
  }

  _Binding<Object?>? _lookup(Type type) {
    Injector? current = this;
    while (current != null) {
      final binding = current._bindings[type];
      if (binding != null) return binding;
      current = current.parent;
    }
    return null;
  }

  _Binding<T> _put<T>(
    _Lifetime lifetime,
    T Function() create,
    DisposeCallback<T>? dispose,
  ) {
    _ensureNotDisposed();
    final binding = _Binding<T>(lifetime, create, dispose);
    _bindings[T] = binding;
    return binding;
  }

  void _ensureNotDisposed() {
    if (_disposed) {
      throw StateError('Injector${name == null ? '' : ' "$name"'} '
          'has been disposed.');
    }
  }

  @override
  String toString() => 'Injector(${name ?? 'unnamed'}, '
      '${_bindings.length} binding(s))';
}
