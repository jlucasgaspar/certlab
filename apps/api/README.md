# @certlab/api

Hono API of Certlab. One portable application (`src/app.ts`) is exposed through thin entry points: a Node server for local development (`src/node-server.ts`) and an AWS Lambda handler for an API Gateway HTTP API (`src/lambda.ts`). The application and its routes never import an adapter. See [ADR-0003](../../docs/adr/0003-backend-typescript-hono.md).

The endpoint needs no AWS credentials, Neon or database variables.

## Run locally

From the repository root, after `pnpm install --frozen-lockfile`:

```sh
pnpm --filter @certlab/api dev
```

The server listens on `http://localhost:3000` and restarts on changes. Set `PORT` to use another port. If the port is taken, startup fails with the `EADDRINUSE` error instead of hanging.

## Lambda package

```sh
pnpm --filter @certlab/api package:lambda
```

`scripts/package-lambda.mjs` bundles `src/lambda.ts` with esbuild (ESM, target `node26`, one file) into `dist/lambda-package/index.mjs` and writes `dist/lambda-package/lambda.zip`. The zip is deterministic: one stored entry, fixed timestamp and permissions, so the same commit and locked dependencies produce the same SHA-256, which the script prints. The `Stage Terraform` workflow builds it before the plan and Terraform uploads it with `filename` and `source_code_hash`. The zip is never committed. The Lambda handler is `index.handler`. See [docs/stage-api-deploy.md](../../docs/stage-api-deploy.md).

## `GET /health`

Liveness check. It verifies that the process answers and nothing else; it checks no dependency and sits outside the `/v1` business routes.

```sh
curl -i http://localhost:3000/health
```

```http
HTTP/1.1 200 OK
content-type: application/json

{"status":"ok"}
```

## Request id

Every response, including errors and 404s, carries an `X-Request-Id` header. A valid incoming `X-Request-Id` (up to 255 characters of letters, digits, `-`, `_` and `=`) is kept; otherwise the API generates a UUID. The middleware is Hono's `hono/request-id`, registered in `src/app.ts`, so Node and Lambda behave the same.

## Errors

Every error produced by the application uses one envelope, defined in `@certlab/contracts/errors`:

```json
{ "error": { "code": "not_found", "message": "The requested resource was not found." } }
```

- A path that matches no route answers `404` through the Hono not-found handler.
- `code` is stable and the same in every language. Clients branch on `code`, never on `message`.
- `message` follows the `Accept-Language` request header (`en` or `pt-BR`) and `Content-Language` states the language delivered. A missing header, or one without a supported language, falls back to `en`. The wildcard `*` selects `en` unless an explicit supported language has a higher quality.

```sh
curl -i -H 'Accept-Language: pt-BR' http://localhost:3000/does-not-exist
```

The negotiation lives in `src/http/language.ts` and the response builder in `src/http/errors.ts`, so other application errors can reuse them.

## OpenAPI and Swagger UI

The OpenAPI 3.1 document is generated from the route definitions and the Zod schemas of `@certlab/contracts`. The local server serves it, with Swagger UI, in development only:

- Swagger UI: <http://localhost:3000/docs>
- OpenAPI document: <http://localhost:3000/openapi.json>

The Lambda entry point does not serve them. The 404 documented on `GET /health` describes the Hono not-found behavior for any unknown route; `/health` itself never returns it.

## Test and build

```sh
pnpm --filter @certlab/api test
pnpm --filter @certlab/api typecheck
pnpm --filter @certlab/api build
```

The tests call the app with `app.request()`, start the Node server on a free localhost port, and invoke the Lambda handler with an HTTP API payload 2.0 event (`test/fixtures/http-api-v2-event.ts`). Bundling the Lambda artifact is part of the stage deploy work, see [docs/stage-api-deploy.md](../../docs/stage-api-deploy.md).
