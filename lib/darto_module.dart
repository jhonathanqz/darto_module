/// Modular architecture for [darto](https://pub.dev/packages/darto) servers.
///
/// * [DartoModule] / [ModuleRoute] / [DartoModular] — feature modules with
///   nested modules, imports, scoped dependency injection and module
///   middlewares.
/// * [Injector] — a hierarchical DI container (singleton, lazy singleton and
///   factory bindings, scopes and disposal).
/// * [Result] — a sealed success/failure type for use cases and
///   repositories.
/// * [ResultHandler] and [ErrorApi] — consistent JSON success and error
///   responses mapped to HTTP status codes.
library;

export 'src/darto_modular.dart';
export 'src/error_api.dart';
export 'src/injector.dart';
export 'src/module.dart';
export 'src/module_router.dart';
export 'src/result.dart';
export 'src/result_handler.dart';
