# Proxied Web Assets Example

Demonstrates proxying static web assets from another server while remapping the URL path prefix:
- [`server.dart`](server.dart) serves `example/static_site/public` (including nested `assets/`) under the `/static/` path on `http://localhost:8082/static/`.
- [`reserve.yaml`](reserve.yaml) listens on `http://localhost:5435`, proxies `/web/` → `http://localhost:8082/static` (remapping `/web/...` to `/static/...`), and proxies `/api/` → `http://localhost.direct:8081` with `cookie` (`allow-secure: false`).

## Running

1. Start the shared API server from the `reserve` repository root:

   ```bash
   dart run example/api_server/server.dart
   ```

2. In another terminal, start the static asset origin server from the `reserve` repository root:

   ```bash
   dart run example/proxied_web/server.dart
   ```

3. In a third terminal, start ReServe from the `reserve` repository root:

   ```bash
   dart run bin/reserve.dart -c example/proxied_web/reserve.yaml
   ```

4. Open `http://localhost:5435/web/` in your browser.
