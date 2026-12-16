# ReServe

![ReServe](https://raw.githubusercontent.com/islandlifetechnologies/reserve/main/assets/banner-800w.jpeg)

**Table of Contents**

<!-- START doctoc generated TOC please keep comment here to allow auto update -->
<!-- DON'T EDIT THIS SECTION, INSTEAD RE-RUN doctoc TO UPDATE -->

- [What is ReServe](#what-is-reserve)
- [Usage](#usage)
- [Config](#config)
- [Routes](#routes)
- [Interceptors](#interceptors)
  - [Built In Interceptors](#built-in-interceptors)
    - [cookie](#cookie)
    - [cors](#cors)
    - [remove-headers](#remove-headers)
    - [replace-body](#replace-body)
    - [replace-headers](#replace-headers)
    - [serve-files](#serve-files)
    - [set-headers](#set-headers)
    - [set-response](#set-response)
- [Examples](#examples)
- [HTTPS](#https)

<!-- END doctoc -->

## What is ReServe

ReServe is a server that acts as a reverse proxy, but can also alter the responses for things like secure cookies and redirects where the backend service provides domain names.

It supports either HTTP or HTTPS. It is designed for web developers who need to test against live APIs that don't support CORS for local development or utilize cookies that are locked to a domain or are secure.

---

## Usage

**Installing**

```bash
dart pub global activate reserve
```

**Running**

```bash
reserve [(-c || --config) configfile.yaml]
```

For more information on the configuration, see the [config](#config) section below.

---

## Config

The ReServe configuration has a search path. It utilizes a search path to locate the confiration which is:

1. If a `config` param is set, the file passed in that parameter.
1. `reserve.yaml` in the current directory.
1. `web_dev_config.yaml` in the current directory, utilizing the `reserve` key.
1. `pubspec_overrides.yaml` in the current directory, utilizing the `reserve` key.
1. `pubspec.yaml` in the current directory, utilizing the `reserve` key.

**Schema**

| Key            | Default     | Example                           | Description                                                                                                                                                    |
| -------------- | ----------- | --------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `vars`         | _n/a_       | See [Vars](#vars)                 | Variables that can be utilized throughout the config and the [set-response](#set-response) interceptor.                                                        |
| `host`         | `localhost` | `localhost.direct`                | The host name the server will listen on.                                                                                                                       |
| `port`         | `5433`      | `8080`                            | The port the server will listen on.                                                                                                                            |
| `log`          | `config`    | `finest`                          | The log level to emit server level events.                                                                                                                     |
| `origin`       | _n/a_       | `https://www.example.com`         | Used if this is a middleware proxy. The `origin` will be used as the origin, referer, and cookie domains when communicating between the caller and the target. |
| `proxy`        | _n/a_       | `localhost:8888`                  | Used if a web debugging proxy is being used to assist in debugging network issues. Omit otherwise.                                                             |
| `https`        | _n/a_       | See [HTTPS](#https)               | Include if, and only if, you wish ReServe to serve via HTTPS.                                                                                                  |
| `interceptors` | _n/a_       | See [Interceptors](#interceptors) | The list of interceptors to apply to all of the proxied requests and responses.                                                                                |

**Example**

```yaml
vars:
  api-server: https://api.example.com
  host: localhost
  port: 8080
  web-server: https://www.example.com
host: ${vars.host}
port: ${vars.port}
routes:
  /api/:
    log: fine
    redirect: ${vars['api-server']}
    interceptors:
      - type: cookie
        with:
          allow-secure: false
  /:
    log: warn
    redirect: ${vars['web-server']}
    interceptors:
      - type: remove-headers
        with:
          headers:
            - cache-control
            - pragma
      - type: cookie
        with:
          allow-secure: false
      - type: replace-body
        with:
          from: ${vars['api-server']}
          replace: http://${vars.host}:${vars.port}
```

---

### Vars

A section that contains variables. The viarbles may not reference other variables, however, they can be [template expressions](https://pub.dev/packages/template_expressions).

For example, let's say you have a local configuration file named: `dev_config.yaml`...

```yaml
api-server: https://api.example.com
key-not-for-an-api: dEfinateLyN0t@nAp!K3y
```

... and you want to store that in a variable named "config". To do so, you could create a vars section like:

```yaml
vars:
  # yaon.decode() // handles either YAML or JSON seamlessly as an input
  # File(path).readAsStringSync // Reads a file using the synchronous I/O
  config: ${yaon.decode(File('dev_config.yaml').readAsStringSync())}
```

Then if you wanted to reference those entries, you could create a route as follows:

```yaml
routes:
  /api/:
    redirect: ${vars.config['api-server']}
    interceptors:
      - type: set-headers
        with:
          headers:
            x-key-not-for-apis: ${vars.config['key-not-for-an-api']}
```

---

## Routes

The routes are a key / value pair. The key is the path to listen on for the route. Every URL prefixed by that value will be matched to the route. In RegExp form, it's effectively `${key}.*`.

Routes are evaluated in order and the first match is used. If no route matches then a 404 will be thrown.

**Schema**

| Key            | Default  | Example                           | Description                                   |
| -------------- | -------- | --------------------------------- | --------------------------------------------- |
| `log`          | `config` | `finest`                          | The log level to emit server level events.    |
| `redirect`     | _n/a_    | `https://api.example.com`         | The URL to redirect the route to.             |
| `interceptors` | _n/a_    | See [Interceptors](#interceptors) | The interceptors to apply to just this route. |

---

## Interceptors

| Key    | Example  | Description                                  |
| ------ | -------- | -------------------------------------------- |
| `type` | `cookie` | The specific identifier for the interceptor. |
| `with` | _Map_    | The parameters to pass to the interceptor.   |

### Built In Interceptors

| Type              |      Request       |      Response      | Description                                                                                               |
| ----------------- | :----------------: | :----------------: | --------------------------------------------------------------------------------------------------------- |
| [cookie]          |        :x:         | :white_check_mark: | Alters the cookie headers to make them seem as if they are passed directly between the source and target. |
| [cors]            | :white_check_mark: | :white_check_mark: | Adds CORS related headers to requests and automatically handles OPTIONS calls.                            |
| [remove-headers]  | :white_check_mark: | :white_check_mark: | Removes a set of headers.                                                                                 |
| [replace-body]    |        :x:         | :white_check_mark: | Replaces text within the response body.                                                                   |
| [replace-headers] | :white_check_mark: | :white_check_mark: | Replaces the value of headers.                                                                            |
| [serve-files]     | :white_check_mark: |        :x:         | Serves static files from a local directory while preventing path traversal outside that directory.        |
| [set-headers]     | :white_check_mark: | :white_check_mark: | Sets a mapping of key / value pairs on the request and/or response.                                       |
| [set-response]    |        :x:         | :white_check_mark: | Sets the entire response. Used mainly for mock responses.                                                 |

<!-- Links -->

[cookie]: #cookie
[cors]: #cors
[remove-headers]: #remove-headers
[replace-body]: #replace-body
[replace-headers]: #replace-headers
[serve-files]: #serve-files
[set-headers]: #set-headers
[set-response]: #set-response

#### cookie

Performs cookie modifications to make it appear as if the cookies are sent directly between the source and target without any middleware.

**Parameters**

| Key            | Default | Description                                                                                                              |
| -------------- | ------- | ------------------------------------------------------------------------------------------------------------------------ |
| `allow-secure` | `true`  | Set to `false` to remove the `Secure` attribute from `set-cookie` headers so that the cookies can be used by HTTP sites. |

#### cors

Automatically responds to `OPTIONS` based requests with CORS information and augments responses with the same CORS information.

**Parameters**

| Key                  | Default                                                                                          | Description                                                                                                |
| -------------------- | ------------------------------------------------------------------------------------------------ | ---------------------------------------------------------------------------------------------------------- |
| `additional-headers` | `[]`                                                                                             | Convenience option to easily set additional headers in addition to the default headers.                    |
| `allow-credentials`  | `false`                                                                                          | Set to `true` to allow credentials to be sent from the client.                                             |
| `allow-headers`      | `accept, accept-encoding, accept-language, content-type, dnt, if-none-match, origin, user-agent` | Set to the base list of headers to allow. The `additional-headers` will be sent in addition to this value. |
| `allow-methods`      | `DELETE, GET, OPTIONS, PATCH, POST, PUT`                                                         | The list of methods to send to the client to be allowed.                                                   |
| `expose-headers`     | `[]`                                                                                             | Which response headers should be made available to scripts running in the browser.                         |
| `max-age`            | 24 Hours                                                                                         | Number of seconds the CORS request is valid for before a client should re-request.                         |

#### remove-headers

Removes the headers with the given keys from the request and / or response.

**Parameters**

| Key        | Default | Description                                 |
| ---------- | ------- | ------------------------------------------- |
| `headers`  | `[]`    | The set of case-insensitive keys to remove. |
| `request`  | `true`  | Alters the request headers when `true`.     |
| `response` | `true`  | Alters the response headers when `true`.    |

#### replace-body

Replaces all instances of `from` in the response body with the value in `replace`. No-ops when the body is not a textual content type.

**Parameters**

| Key       | Default | Description                                  |
| --------- | ------- | -------------------------------------------- |
| `from`    | _n/a_   | The value to find to replace.                |
| `replace` | _n/a_   | The replacement to apply to the found value. |

#### replace-headers

Replaces all instances of `from` in the headers with the value in `replace`.

**Parameters**

| Key        | Default | Description                                  |
| ---------- | ------- | -------------------------------------------- |
| `from`     | _n/a_   | The value to find to replace.                |
| `replace`  | _n/a_   | The replacement to apply to the found value. |
| `request`  | `true`  | Alters the request headers when `true`.      |
| `response` | `true`  | Alters the response headers when `true`.     |

#### serve-files

Serves static files from a local directory (`path`). All files and subdirectories within `path` are allowed, while any path traversal or symlink attempting to escape `path` is blocked with `403 Forbidden`.

**Parameters**

| Key           | Default      | Description                                                                                         |
| ------------- | ------------ | --------------------------------------------------------------------------------------------------- |
| `path`        | `.`          | Local directory path (absolute or relative to the config file) to serve files from.                 |
| `index`       | `index.html` | Default file to serve when a directory is requested. Set to `null` or `""` to disable.              |
| `headers`     | `{}`         | Optional key / value pair map of additional response headers to set.                                |
| `fallthrough` | `false`      | When `true`, passes requests to subsequent interceptors / `redirect` if a file is not found (`404`).|

#### set-headers

Sets the given headers on the request and / or response.

**Parameters**

| Key        | Default | Description                                 |
| ---------- | ------- | ------------------------------------------- |
| `headers`  | `{}`    | The key / value pair map of headers to set. |
| `request`  | `true`  | Alters the request headers when `true`.     |
| `response` | `true`  | Alters the response headers when `true`.    |

#### set-response

Performs cookie modifications to make it appear as if the cookies are sent directly between the source and target without any middleware.

**Parameters**

| Key           | Default | Description                                            |
| ------------- | ------- | ------------------------------------------------------ |
| `body`        | _n/a_   | The file name of the file to use as the response body. |
| `headers`     | `[]`    | The key / value pair map of headers to set.            |
| `status-code` | `200`   | The status code to set.                                |

---

## Examples

See [`example/`](example/README.md) for runnable examples demonstrating ReServe's proxy, CORS, cookie rewriting, and static file serving capabilities:

- **[Shared API Server](example/api_server/README.md)**: A local cookie-gated HTTP server on `http://localhost.direct:8081` with no CORS headers and a `session` cookie domain-locked to `localhost.direct`.
- **[Flutter Web App](example/flutter_app/README.md)**: A Flutter web app on `localhost` calling the `localhost.direct` API server through ReServe using `cors` (`allow-credentials: true`) and `cookie` (`allow-secure: false`).
- **[Static Site](example/static_site/README.md)**: A static HTML/CSS/JS site (with nested `assets/`) served directly by ReServe via `serve-files` while proxying `/api/` to the shared API server.
- **[Proxied Web Assets](example/proxied_web/README.md)**: A Dart static asset server hosting files under `/static/` that ReServe proxies and remaps to `/web/` alongside `/api/`.

---

## HTTPS

Information related to the security context that is built from a certificate chain and private key.

**Parameters**

| Key        | Description                                       |
| ---------- | ------------------------------------------------- |
| `certfile` | Path to the certificate chain file.               |
| `certpass` | Optional password for the certificate chain file. |
| `keyfile`  | Path to the private key file.                     |
| `keypass`  | Optional password for the private key file.       |
