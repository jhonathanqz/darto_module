import 'dart:async';

import 'package:darto/darto.dart';

import 'injector.dart';
import 'module.dart';
import 'result_handler.dart';

/// Bootstraps a darto application from a list of [DartoModule]s.
///
/// ```dart
/// Future<void> main() async {
///   final app = Darto();
///
///   final modular = DartoModular.bootstrap(
///     app,
///     binds: (i) => i.registerInstance<AppConfig>(AppConfig.fromEnv()),
///     modules: [
///       ModuleRoute('/health', HealthModule()),
///       ModuleRoute('/users', UsersModule()),
///     ],
///   );
///
///   await app.serve(port: 3000);
///   await modular.dispose();
/// }
/// ```
class DartoModular {
  /// Creates a modular host for [app].
  ///
  /// [injector] is the root injector shared by every module; a new one is
  /// created when omitted (pass `Injector.instance` to share the global
  /// injector). [binds] registers application-wide dependencies in it.
  DartoModular(
    this.app, {
    Injector? injector,
    void Function(Injector i)? binds,
  })  : injector = injector ?? Injector(name: 'root'),
        _ownsInjector = injector == null {
    binds?.call(this.injector);
  }

  /// Creates a [DartoModular] for [app], mounts [modules] in order and, when
  /// [handleErrors] is `true` (the default), installs
  /// [ResultHandler.onError] and [ResultHandler.routeNotFound] as the
  /// application error and not-found handlers.
  factory DartoModular.bootstrap(
    Darto app, {
    required List<ModuleRoute> modules,
    Injector? injector,
    void Function(Injector i)? binds,
    bool handleErrors = true,
  }) {
    final modular = DartoModular(app, injector: injector, binds: binds);
    if (handleErrors) modular.useErrorHandler();
    modular.modules(modules);
    return modular;
  }

  /// The darto application modules are mounted on.
  final Darto app;

  /// The root injector, parent of every module scope.
  final Injector injector;

  final bool _ownsInjector;
  final List<ModuleRoute> _mounted = [];

  /// The modules mounted so far, in mount order.
  List<ModuleRoute> get mounted => List.unmodifiable(_mounted);

  /// Mounts [module] at [path] (`''` or `'/'` for the root).
  DartoModular module(String path, DartoModule module) {
    final prefix = path == '/' ? '' : path;
    module.mount(app.group(prefix), injector);
    _mounted.add(ModuleRoute(path, module));
    return this;
  }

  /// Mounts every module in [routes], in order.
  DartoModular modules(List<ModuleRoute> routes) {
    for (final route in routes) {
      module(route.path, route.module);
    }
    return this;
  }

  /// Answers uncaught exceptions with [ResultHandler.errorHandler] and
  /// unknown routes with [ResultHandler.routeNotFound].
  DartoModular useErrorHandler() {
    app.onError(ResultHandler.onError);
    app.notFound(ResultHandler.routeNotFound);
    return this;
  }

  /// Disposes every mounted module in reverse order and, when the root
  /// injector was created by this instance, the root injector as well.
  ///
  /// Call it after `app.stop()` / when `app.serve()` completes.
  Future<void> dispose() async {
    for (final route in _mounted.reversed.toList()) {
      await route.module.dispose();
    }
    _mounted.clear();
    if (_ownsInjector) await injector.dispose();
  }
}
