import 'dart:io';

import 'package:path/path.dart' as p;

/// Static asset origin server for the `proxied_web` example.
///
/// Serves `example/static_site/public` under the `/static` path prefix on
/// `http://localhost:8082/static/` so ReServe can proxy `/web/` -> `/static/`.
Future<void> main(List<String> args) async {
  const port = 8082;
  const mountPrefix = '/static';

  final scriptDir = p.dirname(Platform.script.toFilePath());
  final publicDir = Directory(
    p.normalize(p.join(scriptDir, '..', 'static_site', 'public')),
  );
  if (!publicDir.existsSync()) {
    stderr.writeln('Error: public directory not found at ${publicDir.path}');
    exit(1);
  }
  final canonicalRoot = publicDir.resolveSymbolicLinksSync();

  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
  stdout.writeln(
    'Static asset server listening on http://localhost:$port$mountPrefix/',
  );

  await for (final request in server) {
    final reqPath = request.uri.path;
    stdout.writeln('${request.method} $reqPath');

    if (request.method != 'GET' && request.method != 'HEAD') {
      request.response
        ..statusCode = HttpStatus.methodNotAllowed
        ..write('Method Not Allowed');
      await request.response.close();
      continue;
    }

    if (reqPath != mountPrefix && !reqPath.startsWith('$mountPrefix/')) {
      request.response
        ..statusCode = HttpStatus.notFound
        ..write('Not Found: expected path under $mountPrefix/');
      await request.response.close();
      continue;
    }

    var relativePath = reqPath.substring(mountPrefix.length);
    while (relativePath.startsWith('/')) {
      relativePath = relativePath.substring(1);
    }
    if (relativePath.isEmpty) {
      relativePath = 'index.html';
    }

    final targetPath = p.normalize(p.join(canonicalRoot, relativePath));
    if (targetPath != canonicalRoot && !p.isWithin(canonicalRoot, targetPath)) {
      request.response
        ..statusCode = HttpStatus.forbidden
        ..write('Forbidden');
      await request.response.close();
      continue;
    }

    var file = File(targetPath);
    if (Directory(targetPath).existsSync()) {
      file = File(p.join(targetPath, 'index.html'));
    }

    if (!file.existsSync()) {
      request.response
        ..statusCode = HttpStatus.notFound
        ..write('Not Found');
      await request.response.close();
      continue;
    }

    final canonicalFile = file.resolveSymbolicLinksSync();
    if (!p.isWithin(canonicalRoot, canonicalFile)) {
      request.response
        ..statusCode = HttpStatus.forbidden
        ..write('Forbidden');
      await request.response.close();
      continue;
    }

    final contentType = switch (p.extension(canonicalFile).toLowerCase()) {
      '.html' => ContentType.html,
      '.css' => ContentType('text', 'css', charset: 'utf-8'),
      '.js' => ContentType('application', 'javascript', charset: 'utf-8'),
      '.json' => ContentType.json,
      _ => ContentType.binary,
    };

    request.response
      ..statusCode = HttpStatus.ok
      ..headers.contentType = contentType;
    if (request.method == 'GET') {
      request.response.add(await file.readAsBytes());
    }
    await request.response.close();
  }
}
