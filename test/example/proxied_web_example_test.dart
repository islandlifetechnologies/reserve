import 'dart:io';

import 'package:file/local.dart';
import 'package:path/path.dart' as p;
import 'package:reserve/reserve.dart';
import 'package:reserve/src/reserve_handler.dart';
import 'package:shelf/shelf.dart' as shelf;
import 'package:test/test.dart';

void main() {
  group('proxied_web example', () {
    test('loads reserve.yaml with /api/ and /web/ -> /static routes', () {
      final config = ServerConfig.fromFile(
        const LocalFileSystem().file('example/proxied_web/reserve.yaml'),
      );

      expect(config.host, 'localhost');
      expect(config.port, 5435);
      expect(config.routes.keys, ['/api/', '/web/']);

      expect(
        config.routes['/api/']!.redirect,
        Uri.parse('http://localhost.direct:8081'),
      );
      expect(
        config.routes['/web/']!.redirect,
        Uri.parse('http://localhost:8082/static'),
      );
    });

    test(
      'proxies /web/ requests to upstream /static/ including nested assets',
      () async {
        final publicDir = Directory('example/static_site/public');
        final origin = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        final requestedPaths = <String>[];

        origin.listen((req) async {
          requestedPaths.add(req.uri.path);
          const prefix = '/static';
          if (!req.uri.path.startsWith(prefix)) {
            req.response.statusCode = HttpStatus.notFound;
            await req.response.close();
            return;
          }
          var rel = req.uri.path.substring(prefix.length);
          while (rel.startsWith('/')) {
            rel = rel.substring(1);
          }
          if (rel.isEmpty) {
            rel = 'index.html';
          }
          final file = File(p.join(publicDir.path, rel));
          if (!file.existsSync()) {
            req.response.statusCode = HttpStatus.notFound;
            await req.response.close();
            return;
          }
          final contentType = switch (p.extension(file.path)) {
            '.html' => ContentType.html,
            '.css' => ContentType('text', 'css', charset: 'utf-8'),
            '.js' => ContentType('application', 'javascript', charset: 'utf-8'),
            _ => ContentType.binary,
          };
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = contentType
            ..add(await file.readAsBytes());
          await req.response.close();
        });

        try {
          final config = ServerConfig.fromFile(
            const LocalFileSystem().file('example/proxied_web/reserve.yaml'),
          );
          final webRoute = ReServeRoute(
            path: '/web/',
            redirect: Uri.parse('http://127.0.0.1:${origin.port}/static'),
          );
          final handler = ReServeHandler(config: config, route: webRoute);

          final indexRes = await handler.process(
            shelf.Request('GET', Uri.parse('http://localhost:5435/web/')),
          );
          expect(indexRes.statusCode, 200);
          expect(await indexRes.readAsString(), contains('assets/app.js'));

          final jsRes = await handler.process(
            shelf.Request(
              'GET',
              Uri.parse('http://localhost:5435/web/assets/app.js'),
            ),
          );
          expect(jsRes.statusCode, 200);
          expect(
            jsRes.headers['content-type'],
            startsWith('application/javascript'),
          );

          final cssRes = await handler.process(
            shelf.Request(
              'GET',
              Uri.parse('http://localhost:5435/web/assets/style.css'),
            ),
          );
          expect(cssRes.statusCode, 200);
          expect(cssRes.headers['content-type'], startsWith('text/css'));

          final missingRes = await handler.process(
            shelf.Request(
              'GET',
              Uri.parse('http://localhost:5435/web/missing.txt'),
            ),
          );
          expect(missingRes.statusCode, 404);

          expect(requestedPaths, [
            '/static/',
            '/static/assets/app.js',
            '/static/assets/style.css',
            '/static/missing.txt',
          ]);
        } finally {
          await origin.close(force: true);
        }
      },
    );
  });
}
