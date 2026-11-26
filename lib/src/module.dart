import 'dart:async';

import 'package:darto/darto.dart';

import 'injector.dart';
import 'module_router.dart';

/// The global [Injector], kept for compatibility with 0.0.1.
///
/// Prefer the injector passed to the module hooks, or [DartoModular.injector].
final Injector inject = Injector.instance;

/// A nested module mounted at [path], relative to its parent module.
///
/// ```dart
/// class ApiModule extends DartoModule {
///   @override
///   List<ModuleRoute> get modules => [
///         ModuleRoute('/users', UsersModule()),
///         ModuleRoute('/orders', OrdersModule()),
///       ];
///   ...
/// }
/// ```
class ModuleRoute {
  /// Mounts [module] at [path].
  const ModuleRoute(this.path, this.module);

  /// The path prefix of [module], e.g. `/users`.
  final String path;

  /// The module mounted at [path].
  final DartoModule module;

  @override
  String toString() => 'ModuleRoute($path, ${module.runtimeType})';
}

/// Base class of a feature module: a set of dependencies (binds), routes,
/// middlewares and nested modules that can be mounted under a path prefix.
///
/// ```dart
/// class UsersModule extends DartoModule {
///   @override
///   List<Middleware> get middlewares => [authMiddleware];
///
///   @override
///   void onBinds(Injector i) {
///     i.registerLazySingleton<UserRepository>(() => MemoryUserRepository());
///     i.registerFactory(() => UserController(i.get<UserRepository>()));
///   }
///
///   @override
///   void onConfigureRoutes(Router router, Injector i) {
///     final controller = i.get<UserController>();
///     router.get('/', [], controller.list);
///     router.get('/:id', [], controller.findById);
///   }
/// }
/// ```
///
/// ## Lifecycle
///
/// When a module is mounted (with [DartoModular.module] or [init]):
///
/// 1. [exportedBinds] of every module in [imports] (recursively) and of this
///    module are registered in the **root** injector — once per module type
///    and root injector, no matter how many modules import them.
/// 2. A new **module scope** is created as a child of the parent scope (the
///    parent module's scope, or the root injector) and [onBinds] registers
///    the module-private dependencies in it.
/// 3. Nested [modules] are mounted under this module's path, inheriting its
///    scope and [middlewares].
/// 4. [onConfigureRoutes] registers the routes on a [ModuleRouter] that
///    prepends [middlewares] to every route.
/// 5. [onReady] is called.
///
/// [dispose] (called by [DartoModular.dispose]) runs [onDispose] and then
/// disposes every scope created for this module.
abstract class DartoModule {
  final List<Injector> _scopes = [];
  final List<DartoModule> _mountedChildren = [];

  /// Modules whose [exportedBinds] this module depends on.
  ///
  /// Imported modules only contribute dependencies: their routes are not
  /// mounted. Use [modules] to mount nested modules.
  List<DartoModule> get imports => const [];

  /// Nested modules mounted under this module's path.
  ///
  /// Nested modules are mounted before [onConfigureRoutes] runs, so their
  /// (more specific) routes take precedence over parametrized routes of this
  /// module such as `/:id`.
  List<ModuleRoute> get modules => const [];

  /// Middlewares applied to every route of this module and of its nested
  /// [modules], in order, before the per-route middlewares.
  ///
  /// Read once per mount, right after [onBinds], so it can resolve
  /// dependencies through [injector].
  List<Middleware> get middlewares => const [];

  /// The scopes created for this module, one per mount (usually one).
  List<Injector> get scopes => List.unmodifiable(_scopes);

  /// The scope of the most recent mount of this module.
  ///
  /// Throws a [StateError] when the module is not mounted.
  Injector get injector {
    if (_scopes.isEmpty) {
      throw StateError('$runtimeType is not mounted yet.');
    }
    return _scopes.last;
  }

  /// Registers dependencies shared with the whole application, in the root
  /// injector. They are visible to every module, including the ones that
  /// [imports] this one.
  ///
  /// Called at most once per root injector, even when the module is imported
  /// by several modules.
  void exportedBinds(Injector i) {}

  /// Registers the module-private dependencies in the module scope [i].
  ///
  /// Dependencies of the parent scopes (root injector, parent modules) can
  /// be resolved from [i] as well.
  void onBinds(Injector i) {}

  /// Registers the module routes. Paths are relative to the module path.
  ///
  /// [router] is a [ModuleRouter], so the module [middlewares] are applied
  /// to every route registered through it.
  void onConfigureRoutes(Router router, Injector i);

  /// Called once the module (and its nested modules) are fully mounted.
  void onReady(Injector i) {}

  /// Called by [dispose] before the module scope is disposed. Close
  /// connections, cancel timers, etc. here.
  FutureOr<void> onDispose(Injector i) {}

  /// Mounts this module on [router], using the global [Injector.instance] as
  /// the parent scope. Kept as the 0.0.1 entry point:
  ///
  /// ```dart
  /// app.route('/health', HealthModule().init);
  /// ```
  ///
  /// Prefer [DartoModular], which owns its injector and can dispose modules.
  void init(Router router) => mount(router, Injector.instance);

  /// Mounts this module on [router] (a router already prefixed with the
  /// module path, e.g. `app.group('/users')`), creating the module scope as
  /// a child of [parent]. See the class documentation for the lifecycle.
  ///
  /// Returns the module scope.
  Injector mount(Router router, Injector parent) {
    _registerExports(parent.root);

    final scope = parent.createScope(name: '$runtimeType');
    _scopes.add(scope);
    onBinds(scope);

    final moduleRouter = router is ModuleRouter
        ? ModuleRouter(router.delegate, [
            ...router.middlewares,
            ...middlewares,
          ])
        : ModuleRouter(router, middlewares);

    for (final child in modules) {
      child.module.mount(moduleRouter.group(child.path), scope);
      _mountedChildren.add(child.module);
    }

    onConfigureRoutes(moduleRouter, scope);
    onReady(scope);
    return scope;
  }

  void _registerExports(Injector root) {
    // The key is marked before recursing, so import cycles terminate.
    root.once((DartoModule, runtimeType), () {
      for (final imported in imports) {
        imported._registerExports(root);
      }
      exportedBinds(root);
    });
  }

  /// Disposes nested modules, calls [onDispose] and disposes the scopes
  /// created for this module.
  Future<void> dispose() async {
    for (final child in _mountedChildren.reversed.toList()) {
      await child.dispose();
    }
    _mountedChildren.clear();
    for (final scope in _scopes.reversed.toList()) {
      await onDispose(scope);
      await scope.dispose();
    }
    _scopes.clear();
  }

  /// Registers the module binds in the global [inject] injector.
  @Deprecated('Use init or DartoModular, which create a module scope. '
      'Will be removed in 1.0.0.')
  void binds() => onBinds(inject);

  /// Registers the module routes on [router], resolving dependencies from
  /// the global [inject] injector.
  @Deprecated('Use init or DartoModular. Will be removed in 1.0.0.')
  void configureRoutes(Router router) => onConfigureRoutes(router, inject);
}
