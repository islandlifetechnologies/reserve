# ReServe Examples

Both examples talk to the same local API server (`example/api_server/server.dart`), which:

- Listens on `http://localhost.direct:8081` (`127.0.0.1:8081`)
- Intentionally returns **no** CORS headers
- Gates `GET /items` behind a `session` cookie issued by `POST /login` and domain-locked to `localhost.direct`

## 0. Start the shared API server

From the repository root:

```bash
dart run example/api_server/server.dart
```

---

## 1. Flutter Web App (`example/flutter_app`)

Flutter runs on `localhost` (e.g. port `8080`) and calls ReServe at `http://localhost:5433/api`, which proxies to `http://localhost.direct:8081` with:
- `cors` (`allow-credentials: true`) so cross-port requests from Flutter's dev server to `localhost:5433` include credentials.
- `cookie` (`allow-secure: false`) so the `Domain=localhost.direct` cookie is rewritten to `.localhost`.

Start ReServe for the Flutter example:

```bash
dart run bin/reserve.dart -c example/flutter_app/reserve.yaml
```

Then run the Flutter web app:

```bash
cd example/flutter_app
flutter run -d chrome --web-port 8080
```

---

## 2. Static Website (`example/static_site`)

ReServe serves the static website directly using the `serve-files` interceptor on `/` and proxies `/api/` to `http://localhost.direct:8081` with `cookie` (`allow-secure: false`).

Start ReServe for the static site example:

```bash
dart run bin/reserve.dart -c example/static_site/reserve.yaml
```

Then open `http://localhost:5434` in your browser.

---

## 3. Proxied Web Assets (`example/proxied_web`)

Demonstrates proxying web assets from another server while remapping the URL path prefix:
- `example/proxied_web/server.dart` serves `example/static_site/public` under `/static/` on `http://localhost:8082/static/`.
- ReServe listens on `http://localhost:5435` and proxies `/web/` -> `http://localhost:8082/static` (so `/web/` maps to `/static/` and `/web/assets/app.js` maps to `/static/assets/app.js`), while `/api/` proxies to `http://localhost.direct:8081` with `cookie` rewriting.

Start the static asset server:

```bash
dart run example/proxied_web/server.dart
```

Start ReServe for the proxied web example:

```bash
dart run bin/reserve.dart -c example/proxied_web/reserve.yaml
```

Then open `http://localhost:5435/web/` in your browser.
