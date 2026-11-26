import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:darto/darto.dart';

/// A response read by [TestServer].
class TestResponse {
  TestResponse(this.statusCode, this.headers, this.body);

  final int statusCode;
  final HttpHeaders headers;
  final String body;

  Object? get json => body.isEmpty ? null : jsonDecode(body);

  Map<String, Object?> get jsonMap => json! as Map<String, Object?>;
}

/// Starts a real darto server on an ephemeral loopback port.
class TestServer {
  TestServer._(this.app, this.port);

  final Darto app;
  final int port;
  final HttpClient _client = HttpClient();
  late final Future<void> _serving;

  static Future<TestServer> start(Darto app) async {
    final listening = Completer<void>();
    final serving = app.serve(
      port: 0,
      host: InternetAddress.loopbackIPv4,
      shutdownSignals: false,
      onListen: listening.complete,
    );
    await listening.future;
    return TestServer._(app, app.port!).._serving = serving;
  }

  Future<TestResponse> request(
    String method,
    String path, {
    Object? json,
    Map<String, String> headers = const {},
  }) async {
    final req = await _client.openUrl(
      method,
      Uri.parse('http://127.0.0.1:$port$path'),
    );
    headers.forEach(req.headers.set);
    if (json != null) {
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(json));
    }
    final res = await req.close();
    final body = await utf8.decodeStream(res);
    return TestResponse(res.statusCode, res.headers, body);
  }

  Future<TestResponse> get(String path,
          {Map<String, String> headers = const {}}) =>
      request('GET', path, headers: headers);

  Future<TestResponse> post(
    String path, {
    Object? json,
    Map<String, String> headers = const {},
  }) =>
      request('POST', path, json: json, headers: headers);

  Future<void> close() async {
    _client.close(force: true);
    await app.stop(drainTimeout: const Duration(seconds: 1));
    await _serving;
  }
}
