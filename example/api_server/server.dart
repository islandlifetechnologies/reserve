import 'dart:convert';
import 'dart:io';

/// Simple local API server for the ReServe examples.
///
/// Listens on 127.0.0.1:8081 (which `localhost.direct` resolves to) and
/// intentionally does NOT send CORS headers. The `/login` endpoint issues a
/// `session` cookie domain-locked to `localhost.direct`, which gates `/items`.
Future<void> main(List<String> args) async {
  const port = 8081;
  const validToken = 'demo-session-token';
  const cookieDomain = 'localhost.direct';

  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
  stdout.writeln(
    'API server listening on http://localhost.direct:$port (127.0.0.1:$port)',
  );

  await for (final request in server) {
    final path = request.uri.path;
    final method = request.method.toUpperCase();
    stdout.writeln('$method $path');

    if (method == 'POST' && path == '/login') {
      final body = await utf8.decodeStream(request);
      var username = 'demo';
      if (body.isNotEmpty) {
        try {
          final decoded = jsonDecode(body);
          if (decoded is Map && decoded['username'] is String) {
            final value = (decoded['username'] as String).trim();
            if (value.isNotEmpty) {
              username = value;
            }
          }
        } catch (_) {
          // Fall back to default username for non-JSON payloads.
        }
      }

      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..headers.add(
          HttpHeaders.setCookieHeader,
          'session=$validToken; Domain=$cookieDomain; Path=/; HttpOnly',
        )
        ..write(
          jsonEncode({
            'message': 'Logged in as $username',
            'username': username,
          }),
        );
      await request.response.close();
      continue;
    }

    if (method == 'POST' && path == '/logout') {
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..headers.add(
          HttpHeaders.setCookieHeader,
          'session=; Domain=$cookieDomain; Path=/; Max-Age=0; HttpOnly',
        )
        ..write(jsonEncode({'message': 'Logged out'}));
      await request.response.close();
      continue;
    }

    if (method == 'GET' && path == '/items') {
      final sessionCookie = request.cookies
          .where((c) => c.name == 'session')
          .firstOrNull;

      if (sessionCookie?.value != validToken) {
        request.response
          ..statusCode = HttpStatus.unauthorized
          ..headers.contentType = ContentType.json
          ..write(
            jsonEncode({
              'error':
                  'Unauthorized: missing or invalid session cookie '
                  '(login via POST /login first).',
            }),
          );
        await request.response.close();
        continue;
      }

      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write(
          jsonEncode({
            'items': [
              {'id': 1, 'name': 'Reverse Proxy', 'status': 'active'},
              {'id': 2, 'name': 'Cookie Rewriter', 'status': 'active'},
              {'id': 3, 'name': 'Static File Server', 'status': 'active'},
            ],
          }),
        );
      await request.response.close();
      continue;
    }

    request.response
      ..statusCode = HttpStatus.notFound
      ..headers.contentType = ContentType.json
      ..write(jsonEncode({'error': 'Not Found: $method $path'}));
    await request.response.close();
  }
}
