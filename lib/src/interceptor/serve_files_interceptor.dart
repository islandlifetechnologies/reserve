import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file/file.dart';
import 'package:path/path.dart' as p;
import 'package:reserve/reserve.dart';

/// Interceptor that serves static files from a local directory while
/// preventing path traversal outside of that directory.
class ServeFilesInterceptor extends RequestInterceptor {
  ServeFilesInterceptor({
    required super.config,
    this._fallthrough = false,
    Map headers = const {},
    this._index = kDefaultIndex,
    this._path = '.',
    super.route,
  }) : _headers = Map<String, String>.from(
         headers.map(
           (key, value) => MapEntry<String, String>(
             key.toString().toLowerCase(),
             value.toString(),
           ),
         ),
       ),
       super(InterceptorType.serveFiles);

  factory ServeFilesInterceptor.builder({
    required ServerConfig config,
    Map<String, dynamic>? params,
    ReServeRoute? route,
  }) => ServeFilesInterceptor(
    config: config,
    fallthrough: Interceptor.parseBool(params?[kParamFallthrough]),
    headers: (params?[kParamHeaders] as Map?) ?? const {},
    index: params?.containsKey(kParamIndex) == true
        ? params![kParamIndex]?.toString()
        : kDefaultIndex,
    path: (params?[kParamPath] ?? '.').toString(),
    route: route,
  );

  static const kDefaultIndex = 'index.html';
  static const kParamFallthrough = 'fallthrough';
  static const kParamHeaders = 'headers';
  static const kParamIndex = 'index';
  static const kParamPath = 'path';

  static const _mimeTypes = <String, String>{
    '.avif': 'image/avif',
    '.css': 'text/css; charset=utf-8',
    '.csv': 'text/csv; charset=utf-8',
    '.gif': 'image/gif',
    '.htm': 'text/html; charset=utf-8',
    '.html': 'text/html; charset=utf-8',
    '.ico': 'image/x-icon',
    '.jpeg': 'image/jpeg',
    '.jpg': 'image/jpeg',
    '.js': 'application/javascript; charset=utf-8',
    '.json': 'application/json; charset=utf-8',
    '.map': 'application/json; charset=utf-8',
    '.md': 'text/markdown; charset=utf-8',
    '.mjs': 'application/javascript; charset=utf-8',
    '.mp3': 'audio/mpeg',
    '.mp4': 'video/mp4',
    '.otf': 'font/otf',
    '.pdf': 'application/pdf',
    '.png': 'image/png',
    '.svg': 'image/svg+xml',
    '.ttf': 'font/ttf',
    '.txt': 'text/plain; charset=utf-8',
    '.wasm': 'application/wasm',
    '.webm': 'video/webm',
    '.webp': 'image/webp',
    '.woff': 'font/woff',
    '.woff2': 'font/woff2',
    '.xml': 'application/xml; charset=utf-8',
    '.yaml': 'application/yaml; charset=utf-8',
    '.yml': 'application/yaml; charset=utf-8',
  };

  final bool _fallthrough;
  final Map<String, String> _headers;
  final String? _index;
  final String _path;

  @override
  FutureOr<(ReServeRequest, ReServeResponse?)> interceptRequest(
    ReServeRequest request,
  ) async {
    if (request.method != 'GET' && request.method != 'HEAD') {
      if (_fallthrough) {
        return (request, null);
      }
      return (
        request,
        ReServeResponse(
          bytes: utf8.encode('Method Not Allowed'),
          headers: [ReServeHeader(key: 'allow', value: 'GET, HEAD')],
          statusCode: 405,
        ),
      );
    }

    final fs = config.fileSystem;
    final fsPath = fs.path;
    final configDir = fsPath.dirname(fs.file(config.path).absolute.path);
    final rawRoot = fsPath.isAbsolute(_path)
        ? _path
        : fsPath.join(configDir, _path);
    final normalizedRoot = fsPath.normalize(rawRoot);

    final String decodedPath;
    try {
      decodedPath = Uri.decodeComponent(request.uri.path);
    } on ArgumentError {
      return (
        request,
        ReServeResponse(
          bytes: utf8.encode('Bad Request'),
          headers: const [],
          statusCode: 400,
        ),
      );
    }

    if (decodedPath.contains('\x00')) {
      logger.warning('Blocked null-byte path attempt: ${request.uri.path}');
      return _forbidden(request);
    }

    var relativePath = decodedPath.replaceAll(r'\', '/');
    relativePath = _stripRoutePrefix(relativePath);
    while (relativePath.startsWith('/')) {
      relativePath = relativePath.substring(1);
    }

    final targetPath = relativePath.isEmpty
        ? normalizedRoot
        : fsPath.normalize(fsPath.join(normalizedRoot, relativePath));

    if (!_isWithinOrEqual(fsPath, normalizedRoot, targetPath)) {
      logger.warning('Blocked path traversal attempt: ${request.uri.path}');
      return _forbidden(request);
    }

    final rootDir = fs.directory(normalizedRoot);
    if (!rootDir.existsSync()) {
      return _notFound(request);
    }

    final File file;
    if (fs.directory(targetPath).existsSync()) {
      final index = _index;
      if (index == null || index.isEmpty) {
        return _notFound(request);
      }
      final indexPath = fsPath.normalize(fsPath.join(targetPath, index));
      if (!_isWithinOrEqual(fsPath, normalizedRoot, indexPath)) {
        logger.warning('Blocked path traversal attempt: ${request.uri.path}');
        return _forbidden(request);
      }
      file = fs.file(indexPath);
    } else {
      file = fs.file(targetPath);
    }

    if (!file.existsSync()) {
      return _notFound(request);
    }

    final canonicalRoot = rootDir.resolveSymbolicLinksSync();
    final canonicalFile = file.resolveSymbolicLinksSync();
    if (!_isWithinOrEqual(fsPath, canonicalRoot, canonicalFile)) {
      logger.warning(
        'Blocked symlink traversal attempt: ${request.uri.path} -> $canonicalFile',
      );
      return _forbidden(request);
    }

    final bytes = request.method == 'HEAD'
        ? Uint8List(0)
        : await file.readAsBytes();

    final ext = fsPath.extension(canonicalFile).toLowerCase();
    final contentType = _mimeTypes[ext] ?? 'application/octet-stream';
    final responseHeaders = <String, String>{
      'content-type': contentType,
      ..._headers,
    };

    return (
      request,
      ReServeResponse(
        bytes: bytes,
        headers: responseHeaders.entries.map(
          (e) => ReServeHeader(key: e.key, value: e.value),
        ),
        statusCode: 200,
      ),
    );
  }

  (ReServeRequest, ReServeResponse) _forbidden(ReServeRequest request) => (
    request,
    ReServeResponse(
      bytes: utf8.encode('Forbidden'),
      headers: const [],
      statusCode: 403,
    ),
  );

  bool _isWithinOrEqual(p.Context fsPath, String root, String target) =>
      target == root || fsPath.isWithin(root, target);

  (ReServeRequest, ReServeResponse?) _notFound(ReServeRequest request) {
    if (_fallthrough) {
      return (request, null);
    }
    return (
      request,
      ReServeResponse(
        bytes: utf8.encode('Not Found'),
        headers: const [],
        statusCode: 404,
      ),
    );
  }

  String _stripRoutePrefix(String path) {
    final routePath = route?.path;
    if (routePath == null || routePath.isEmpty) {
      return path;
    }

    var prefix = routePath.startsWith('/') ? routePath.substring(1) : routePath;
    if (prefix.endsWith('/')) {
      prefix = prefix.substring(0, prefix.length - 1);
    }
    if (prefix.isEmpty) {
      return path;
    }

    final normalized = path.startsWith('/') ? path.substring(1) : path;
    if (normalized == prefix) {
      return '';
    }
    if (normalized.startsWith('$prefix/')) {
      return normalized.substring(prefix.length + 1);
    }

    return normalized;
  }
}
