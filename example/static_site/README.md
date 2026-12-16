# Static Site Example

A static HTML/CSS/JS website served directly by ReServe using the `serve-files` interceptor, calling the shared cookie-gated API server (`http://localhost.direct:8081`) through `/api/`.

[`reserve.yaml`](reserve.yaml) configures:
- `/api/` → proxies to `http://localhost.direct:8081` with `cookie` (`allow-secure: false`) so `Domain=localhost.direct` cookies are rewritten to `.localhost`.
- `/` → serves [`public/`](public/) via `serve-files`, including nested assets under [`public/assets/`](public/assets/).

## Running

1. Start the shared API server from the `reserve` repository root:

   ```bash
   dart run example/api_server/server.dart
   ```

2. In another terminal, start ReServe from the `reserve` repository root:

   ```bash
   dart run bin/reserve.dart -c example/static_site/reserve.yaml
   ```

3. Open `http://localhost:5434` in your browser.
