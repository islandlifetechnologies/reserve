# Flutter Web App Example

A Flutter web application running on `localhost` that calls the local API server (`http://localhost.direct:8081`) through ReServe (`http://localhost:5433/api`).

Because the Flutter dev server runs on a different port on `localhost` and the API server sets no CORS headers and locks its `session` cookie to `localhost.direct`, [`reserve.yaml`](reserve.yaml) configures:
- `cors` (`allow-credentials: true`) to enable cross-origin credentialed requests from the Flutter app.
- `cookie` (`allow-secure: false`) to rewrite `Domain=localhost.direct` to `.localhost`.

## Running

1. Start the shared API server from the `reserve` repository root:

   ```bash
   dart run example/api_server/server.dart
   ```

2. In another terminal, start ReServe from the `reserve` repository root:

   ```bash
   dart run bin/reserve.dart -c example/flutter_app/reserve.yaml
   ```

3. In a third terminal, run the Flutter web app:

   ```bash
   cd example/flutter_app
   flutter run -d chrome --web-port 8080
   ```
