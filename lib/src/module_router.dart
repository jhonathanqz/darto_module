import 'package:darto/darto.dart';

/// A darto [Router] that prepends a list of middlewares to every route it
/// registers.
///
/// [DartoModule] hands a `ModuleRouter` to
/// [DartoModule.onConfigureRoutes], which is how [DartoModule.middlewares]
/// apply to all the routes of a module (and of its nested modules) without
/// leaking to the rest of the application.
///
/// It behaves exactly like the darto [Router] it wraps, except for [use]:
/// darto's `Router.use` registers an application-wide middleware, while
/// `ModuleRouter.use` scopes the middleware to the routes registered *after*
/// it on this router (and on routers created from it with [group]/[route]).
class ModuleRouter extends Router {
  /// Wraps [delegate] (usually a router returned by `app.group(prefix)`),
  /// prepending [middlewares] to every route.
  ModuleRouter(this.delegate, [List<Middleware> middlewares = const []])
      : _middlewares = [...middlewares];

  /// The darto router where routes are actually registered.
  final Router delegate;

  final List<Middleware> _middlewares;

  /// The middlewares currently prepended to every new route.
  List<Middleware> get middlewares => List.unmodifiable(_middlewares);

  List<Middleware> _with(List<Middleware> m) => [..._middlewares, ...m];

  /// Adds [m] to the middlewares of the routes registered from now on through
  /// this router. Unlike darto's `Router.use`, it does not affect other
  /// modules.
  @override
  void use(Middleware m) => _middlewares.add(m);

  @override
  void mount(String path, Middleware m) => delegate.mount(path, m);

  @override
  void get(String path, List<Middleware> m, Handler h) =>
      delegate.get(path, _with(m), h);

  @override
  void post(String path, List<Middleware> m, Handler h) =>
      delegate.post(path, _with(m), h);

  @override
  void put(String path, List<Middleware> m, Handler h) =>
      delegate.put(path, _with(m), h);

  @override
  void patch(String path, List<Middleware> m, Handler h) =>
      delegate.patch(path, _with(m), h);

  @override
  void delete(String path, List<Middleware> m, Handler h) =>
      delegate.delete(path, _with(m), h);

  @override
  void head(String path, List<Middleware> m, Handler h) =>
      delegate.head(path, _with(m), h);

  @override
  void options(String path, List<Middleware> m, Handler h) =>
      delegate.options(path, _with(m), h);

  @override
  void all(String path, List<Middleware> m, Handler h) =>
      delegate.all(path, _with(m), h);

  @override
  void on(
    List<String> methods,
    List<String> paths,
    List<Middleware> m,
    Handler h,
  ) =>
      delegate.on(methods, paths, _with(m), h);

  /// Returns a [ModuleRouter] for [prefix] (relative to this router) that
  /// inherits the current middlewares.
  @override
  ModuleRouter group(String prefix) =>
      ModuleRouter(delegate.group(prefix), _middlewares);

  @override
  RouteChain route(String prefix, [void Function(Router r)? builder]) {
    final snapshot = [..._middlewares];
    final chain = delegate.route(
      prefix,
      builder == null ? null : (r) => builder(ModuleRouter(r, snapshot)),
    );
    return _ModuleRouteChain(chain, snapshot);
  }
}

/// A [RouteChain] that prepends the module middlewares to every route.
class _ModuleRouteChain implements RouteChain {
  _ModuleRouteChain(this._inner, this._middlewares);

  final RouteChain _inner;
  final List<Middleware> _middlewares;

  List<Middleware> _with(List<Middleware> m) => [..._middlewares, ...m];

  @override
  RouteChain get(List<Middleware> m, Handler h) {
    _inner.get(_with(m), h);
    return this;
  }

  @override
  RouteChain post(List<Middleware> m, Handler h) {
    _inner.post(_with(m), h);
    return this;
  }

  @override
  RouteChain put(List<Middleware> m, Handler h) {
    _inner.put(_with(m), h);
    return this;
  }

  @override
  RouteChain patch(List<Middleware> m, Handler h) {
    _inner.patch(_with(m), h);
    return this;
  }

  @override
  RouteChain delete(List<Middleware> m, Handler h) {
    _inner.delete(_with(m), h);
    return this;
  }

  @override
  RouteChain head(List<Middleware> m, Handler h) {
    _inner.head(_with(m), h);
    return this;
  }

  @override
  RouteChain options(List<Middleware> m, Handler h) {
    _inner.options(_with(m), h);
    return this;
  }

  @override
  RouteChain on(List<String> methods, List<Middleware> m, Handler h) {
    _inner.on(methods, _with(m), h);
    return this;
  }
}
