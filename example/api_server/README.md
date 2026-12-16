# Shared API Server Example

A minimal local HTTP API server used by the ReServe examples.

- Listens on `http://localhost.direct:8081` (`127.0.0.1:8081`)
- Intentionally returns **no** CORS headers
- Issues a `session` cookie on `POST /login` that is domain-locked to `localhost.direct`
- Gates `GET /items` behind that `session` cookie (`401` when missing/invalid, `200` when valid)
- Clears the `session` cookie on `POST /logout`

## Running

From the `reserve` repository root:

```bash
dart run example/api_server/server.dart
```
