import 'dart:convert';
import 'dart:io';

import 'package:file/local.dart';

import 'package:reserve/reserve.dart';
import 'package:reserve/src/reserve_handler.dart';
import 'package:shelf/shelf.dart' as shelf;
import 'package:test/test.dart';

void main() {
  group('flutter_app example', () {
    test('loads reserve.yaml with expected routes and interceptors', () {
      final config = ServerConfig.fromFile(
        const LocalFileSystem().file('example/flutter_app/reserve.yaml'),
      );

      expect(config.host, 'localhost');
      expect(config.port, 5433);
      expect(config.routes.keys, ['/api/']);

      final apiRoute = config.routes['/api/']!;
      expect(apiRoute.redirect, Uri.parse('http://localhost.direct:8081'));
      expect(apiRoute.interceptors.map((i) => i.type), [
        InterceptorType.cors,
        InterceptorType.cookie,
      ]);
      expect(apiRoute.interceptors[0].params['allow-credentials'], isTrue);
      expect(apiRoute.interceptors[1].params['allow-secure'], isFalse);
    });

    test('handles CORS preflight, rewrites localhost.direct cookie, and gates /items', () async {
      final backend = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      backend.listen((req) async {
        if (req.method == 'POST' && req.uri.path == '/login') {
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..headers.add(
              HttpHeaders.setCookieHeader,
              'session=demo-session-token; Domain=localhost.direct; Path=/; HttpOnly',
            )
            ..write(jsonEncode({'message': 'Logged in'}));
        } else if (req.method == 'GET' && req.uri.path == '/items') {
          final hasCookie = req.cookies.any(
            (c) => c.name == 'session' && c.value == 'demo-session-token',
          );
          if (!hasCookie) {
            req.response
              ..statusCode = HttpStatus.unauthorized
              ..write(jsonEncode({'error': 'Unauthorized'}));
          } else {
            req.response
              ..statusCode = HttpStatus.ok
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode({
                  'items': [
                    {'id': 1, 'name': 'Item 1'},
                  ],
                }),
              );
          }
        }
        await req.response.close();
      });

      try {
        final fileConfig = ServerConfig.fromFile(
          const LocalFileSystem().file('example/flutter_app/reserve.yaml'),
        );
        final templateRoute = fileConfig.routes['/api/']!;
        final testRoute = ReServeRoute(
          path: '/api/',
          redirect: Uri.parse('http://127.0.0.1:${backend.port}'),
          interceptors: templateRoute.interceptors,
        );
        final handler = ReServeHandler(config: fileConfig, route: testRoute);

        // 1. CORS preflight from Flutter localhost origin
        final preflightRes = await handler.process(
          shelf.Request(
            'OPTIONS',
            Uri.parse('http://localhost:5433/api/login'),
            headers: {'origin': 'http://localhost:8080'},
          ),
        );
        expect(preflightRes.statusCode, 200);
        expect(
          preflightRes.headers['access-control-allow-origin'],
          'http://localhost:8080',
        );
        expect(
          preflightRes.headers['access-control-allow-credentials'],
          'true',
        );

        // 2. Unauthenticated GET /api/items -> 401
        final unauthRes = await handler.process(
          shelf.Request(
            'GET',
            Uri.parse('http://localhost:5433/api/items'),
            headers: {'origin': 'http://localhost:8080'},
          ),
        );
        expect(unauthRes.statusCode, 401);

        // 3. POST /api/login rewrites Domain=localhost.direct -> .localhost
        final loginRes = await handler.process(
          shelf.Request(
            'POST',
            Uri.parse('http://localhost:5433/api/login'),
            headers: {'origin': 'http://localhost:8080'},
          ),
        );
        expect(loginRes.statusCode, 200);
        expect(loginRes.headers['access-control-allow-credentials'], 'true');
        final setCookie = loginRes.headers['set-cookie']!;
        expect(setCookie, contains('Domain=.localhost'));
        expect(setCookie, isNot(contains('localhost.direct')));

        // 4. Authenticated GET /api/items with cookie -> 200
        final authRes = await handler.process(
          shelf.Request(
            'GET',
            Uri.parse('http://localhost:5433/api/items'),
            headers: {
              'origin': 'http://localhost:8080',
              'cookie': 'session=demo-session-token',
            },
          ),
        );
        expect(authRes.statusCode, 200);
        expect(await authRes.readAsString(), contains('Item 1'));
      } finally {
        await backend.close(force: true);
      }
    });
  });
}
