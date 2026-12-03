import { swaggerUI } from '@hono/swagger-ui';
import { OpenAPIHono } from '@hono/zod-openapi';

import { errorResponse } from './http/errors';
import { createHealthRoutes } from './health/routes';
import { openApiConfig } from './openapi';

export interface AppOptions {
  /** Serves `/openapi.json` and the Swagger UI at `/docs`. Local development only. */
  docs?: boolean;
}

/**
 * The runtime independent Hono application. Entry points (Node, Lambda)
 * only adapt it to a runtime; nothing here depends on one.
 */
export function createApp(options: AppOptions = {}) {
  const app = new OpenAPIHono();

  app.route('/', createHealthRoutes());
  app.notFound((c) => errorResponse(c, 404, 'not_found'));

  if (options.docs === true) {
    app.doc31('/openapi.json', openApiConfig);
    app.get('/docs', swaggerUI({ url: '/openapi.json' }));
  }

  return app;
}
