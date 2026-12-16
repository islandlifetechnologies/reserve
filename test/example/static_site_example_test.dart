import 'dart:convert';
import 'dart:io';

import 'package:file/local.dart';

import 'package:reserve/reserve.dart';
import 'package:reserve/src/reserve_handler.dart';
import 'package:shelf/shelf.dart' as shelf;
import 'package:test/test.dart';

void main() {
  group('static_site example', () {
    test('loads reserve.yaml with /api/ proxy and / serve-files route', () {
      final config = ServerConfig.fromFile(
        const LocalFileSystem().file('example/static_site/reserve.yaml'),
      );

      expect(config.host, 'localhost');
      expect(config.port, 5434);
      expect(config.routes.keys, ['/api/', '/']);

      final apiRoute = config.routes['/api/']!;
      expect(apiRoute.redirect, Uri.parse('http://localhost.direct:8081'));
      expect(apiRoute.interceptors.map((i) => i.type), [
        InterceptorType.cookie,
      ]);

      final staticRoute = config.routes['/']!;
      expect(staticRoute.redirect, isNull);
      expect(staticRoute.interceptors.map((i) => i.type), [
        InterceptorType.serveFiles,
      ]);
      expect(staticRoute.interceptors.first.params['path'], 'public');
    });

    test(
      'serves index.html and nested assets/* files and blocks traversal',
      () async {
        final config = ServerConfig.fromFile(
          const LocalFileSystem().file('example/static_site/reserve.yaml'),
        );
        final staticRoute = config.routes['/']!;
        final handler = ReServeHandler(config: config, route: staticRoute);

        final indexRes = await handler.process(
          shelf.Request('GET', Uri.parse('http://localhost:5434/')),
        );
        expect(indexRes.statusCode, 200);
        expect(indexRes.headers['content-type'], startsWith('text/html'));
        final indexBody = await indexRes.readAsString();
        expect(indexBody, contains('assets/style.css'));
        expect(indexBody, contains('assets/app.js'));

        final cssRes = await handler.process(
          shelf.Request(
            'GET',
            Uri.parse('http://localhost:5434/assets/style.css'),
          ),
        );
        expect(cssRes.statusCode, 200);
        expect(cssRes.headers['content-type'], startsWith('text/css'));

        final jsRes = await handler.process(
          shelf.Request(
            'GET',
            Uri.parse('http://localhost:5434/assets/app.js'),
          ),
        );
        expect(jsRes.statusCode, 200);
        expect(
          jsRes.headers['content-type'],
          startsWith('application/javascript'),
        );
        final jsBody = await jsRes.readAsString();
        expect(jsBody, contains('/api/login'));
        expect(jsBody, contains('/api/items'));

        final traversalRes = await handler.process(
          shelf.Request(
            'GET',
            Uri.parse('http://localhost:5434/%2e%2e%2freserve.yaml'),
          ),
        );
        expect(traversalRes.statusCode, 403);
      },
    );

    test('rewrites localhost.direct cookie on /api/login', () async {
      final backend = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      backend.listen((req) async {
        req.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..headers.add(
            HttpHeaders.setCookieHeader,
            'session=demo-session-token; Domain=localhost.direct; Path=/; HttpOnly',
          )
          ..write(jsonEncode({'message': 'Logged in'}));
        await req.response.close();
      });

      try {
        final config = ServerConfig.fromFile(
          const LocalFileSystem().file('example/static_site/reserve.yaml'),
        );
        final apiRoute = ReServeRoute(
          path: '/api/',
          redirect: Uri.parse('http://127.0.0.1:${backend.port}'),
          interceptors: config.routes['/api/']!.interceptors,
        );
        final handler = ReServeHandler(config: config, route: apiRoute);

        final res = await handler.process(
          shelf.Request('POST', Uri.parse('http://localhost:5434/api/login')),
        );
        expect(res.statusCode, 200);
        expect(res.headers['set-cookie'], contains('Domain=.localhost'));
        expect(res.headers['set-cookie'], isNot(contains('localhost.direct')));
      } finally {
        await backend.close(force: true);
      }
    });
  });
}
