import 'dart:convert';
import 'dart:typed_data';

import 'package:file/memory.dart';
import 'package:reserve/reserve.dart';
import 'package:reserve/src/reserve_handler.dart';
import 'package:shelf/shelf.dart' as shelf;
import 'package:test/test.dart';

void main() {
  late MemoryFileSystem fs;
  late ServerConfig config;

  setUp(() {
    fs = MemoryFileSystem();
    fs.directory('/app/public/sub/nested').createSync(recursive: true);
    fs.directory('/app/public_secret').createSync(recursive: true);

    fs.file('/app/reserve.yaml').createSync(recursive: true);
    fs.file('/app/secret.txt')
      ..createSync(recursive: true)
      ..writeAsStringSync('TOP_SECRET');
    fs.file('/app/public_secret/leak.txt')
      ..createSync(recursive: true)
      ..writeAsStringSync('PREFIX_LEAK');

    fs.file('/app/public/index.html')
      ..createSync(recursive: true)
      ..writeAsStringSync('<h1>Home</h1>');
    fs.file('/app/public/style.css')
      ..createSync(recursive: true)
      ..writeAsStringSync('body { color: red; }');
    fs.file('/app/public/sub/index.html')
      ..createSync(recursive: true)
      ..writeAsStringSync('<h1>Sub</h1>');
    fs.file('/app/public/sub/nested/data.json')
      ..createSync(recursive: true)
      ..writeAsStringSync('{"ok":true}');
    fs.file('/app/public/binary.bin')
      ..createSync(recursive: true)
      ..writeAsBytesSync([0, 1, 2, 255]);

    config = ServerConfig(
      fileSystem: fs,
      path: '/app/reserve.yaml',
      routes: const {},
    );
  });

  ReServeRequest makeRequest(String path, {String method = 'GET'}) =>
      ReServeRequest(
        bytes: Uint8List(0),
        headers: const [],
        method: method,
        uri: Uri(path: path),
      );

  group('ServeFilesInterceptor', () {
    test('serves files relative to config path with mime types', () async {
      final interceptor = ServeFilesInterceptor(config: config, path: 'public');

      final (_, cssRes) = await interceptor.interceptRequest(
        makeRequest('/style.css'),
      );
      expect(cssRes!.statusCode, 200);
      expect(cssRes.headers['content-type'], 'text/css; charset=utf-8');
      expect(utf8.decode(cssRes.bytes), 'body { color: red; }');

      final (_, jsonRes) = await interceptor.interceptRequest(
        makeRequest('/sub/nested/data.json'),
      );
      expect(jsonRes!.statusCode, 200);
      expect(
        jsonRes.headers['content-type'],
        'application/json; charset=utf-8',
      );
      expect(utf8.decode(jsonRes.bytes), '{"ok":true}');

      final (_, binRes) = await interceptor.interceptRequest(
        makeRequest('/binary.bin'),
      );
      expect(binRes!.statusCode, 200);
      expect(binRes.headers['content-type'], 'application/octet-stream');
      expect(binRes.bytes, [0, 1, 2, 255]);
    });

    test('serves index.html for directory requests', () async {
      final interceptor = ServeFilesInterceptor(
        config: config,
        path: '/app/public',
      );

      final (_, rootRes) = await interceptor.interceptRequest(makeRequest('/'));
      expect(rootRes!.statusCode, 200);
      expect(rootRes.headers['content-type'], 'text/html; charset=utf-8');
      expect(utf8.decode(rootRes.bytes), '<h1>Home</h1>');

      final (_, subRes) = await interceptor.interceptRequest(
        makeRequest('/sub/'),
      );
      expect(subRes!.statusCode, 200);
      expect(utf8.decode(subRes.bytes), '<h1>Sub</h1>');
    });

    test('disables index serving when index is null or empty', () async {
      final interceptor = ServeFilesInterceptor.builder(
        config: config,
        params: {'path': 'public', 'index': null},
      );

      final (_, res) = await interceptor.interceptRequest(makeRequest('/'));
      expect(res!.statusCode, 404);
    });

    test('supports HEAD and rejects unsupported methods', () async {
      final interceptor = ServeFilesInterceptor(config: config, path: 'public');

      final (_, headRes) = await interceptor.interceptRequest(
        makeRequest('/style.css', method: 'HEAD'),
      );
      expect(headRes!.statusCode, 200);
      expect(headRes.headers['content-type'], 'text/css; charset=utf-8');
      expect(headRes.bytes, isEmpty);

      final (_, postRes) = await interceptor.interceptRequest(
        makeRequest('/style.css', method: 'POST'),
      );
      expect(postRes!.statusCode, 405);
      expect(postRes.headers['allow'], 'GET, HEAD');
    });

    test('applies custom headers', () async {
      final interceptor = ServeFilesInterceptor.builder(
        config: config,
        params: {
          'path': 'public',
          'headers': {'Cache-Control': 'max-age=3600'},
        },
      );

      final (_, res) = await interceptor.interceptRequest(
        makeRequest('/style.css'),
      );
      expect(res!.statusCode, 200);
      expect(res.headers['cache-control'], 'max-age=3600');
    });

    test('returns 404 by default or falls through when enabled', () async {
      final defaultInterceptor = ServeFilesInterceptor(
        config: config,
        path: 'public',
      );
      final (_, notFoundRes) = await defaultInterceptor.interceptRequest(
        makeRequest('/missing.txt'),
      );
      expect(notFoundRes!.statusCode, 404);

      final fallthroughInterceptor = ServeFilesInterceptor.builder(
        config: config,
        params: {'path': 'public', 'fallthrough': true},
      );
      final (_, fallthroughRes) = await fallthroughInterceptor.interceptRequest(
        makeRequest('/missing.txt'),
      );
      expect(fallthroughRes, isNull);
    });

    test('allows in-bounds relative dot segments', () async {
      final interceptor = ServeFilesInterceptor(config: config, path: 'public');

      final (_, res) = await interceptor.interceptRequest(
        makeRequest('/sub/../style.css'),
      );
      expect(res!.statusCode, 200);
      expect(utf8.decode(res.bytes), 'body { color: red; }');
    });

    group('path traversal protection', () {
      late ServeFilesInterceptor interceptor;

      setUp(() {
        interceptor = ServeFilesInterceptor(config: config, path: 'public');
      });

      for (final maliciousPath in [
        '../secret.txt',
        'sub/../../secret.txt',
        '%2e%2e/secret.txt',
        '/%2e%2e%2fsecret.txt',
        '/..%2fsecret.txt',
        '/..%5csecret.txt',
        '../public_secret/leak.txt',
        'sub/../../../app/secret.txt',
        '/%00secret.txt',
      ]) {
        test('blocks $maliciousPath with 403', () async {
          final (_, res) = await interceptor.interceptRequest(
            makeRequest(maliciousPath),
          );
          expect(res!.statusCode, 403);
        });
      }

      test('blocks symlinks pointing outside root', () async {
        fs.link('/app/public/evil_link').createSync('/app/secret.txt');

        final (_, res) = await interceptor.interceptRequest(
          makeRequest('/evil_link'),
        );
        expect(res!.statusCode, 403);
      });

      test('allows symlinks pointing inside root', () async {
        fs
            .link('/app/public/good_link.css')
            .createSync('/app/public/style.css');

        final (_, res) = await interceptor.interceptRequest(
          makeRequest('/good_link.css'),
        );
        expect(res!.statusCode, 200);
        expect(utf8.decode(res.bytes), 'body { color: red; }');
      });

      test('blocks traversal even when fallthrough is true', () async {
        final fallthroughInterceptor = ServeFilesInterceptor(
          config: config,
          path: 'public',
          fallthrough: true,
        );

        final (_, res) = await fallthroughInterceptor.interceptRequest(
          makeRequest('../secret.txt'),
        );
        expect(res!.statusCode, 403);
      });
    });

    test('strips route prefix and works via ReServeHandler and JSON', () async {
      final route = ReServeRoute.fromJson({
        'path': '/static/',
        'interceptors': [
          {
            'type': 'serve-files',
            'with': {'path': 'public'},
          },
        ],
      });
      route.path = '/static/';

      final handler = ReServeHandler(config: config, route: route);

      final okResponse = await handler.process(
        shelf.Request(
          'GET',
          Uri.parse('http://localhost:5433/static/style.css'),
        ),
      );
      expect(okResponse.statusCode, 200);
      expect(await okResponse.readAsString(), 'body { color: red; }');

      final blockedResponse = await handler.process(
        shelf.Request(
          'GET',
          Uri.parse('http://localhost:5433/static/%2e%2e%2fsecret.txt'),
        ),
      );
      expect(blockedResponse.statusCode, 403);
    });
  });
}
