import { errorEnvelopeSchema } from '@certlab/contracts/errors';
import { healthResponseSchema } from '@certlab/contracts/health';
import type { Context } from 'aws-lambda';
import { describe, expect, it } from 'vitest';

import { handler } from '../src/lambda';
import { httpApiEvent } from './fixtures/http-api-v2-event';

const context = {} as Context;

describe('Lambda adapter', () => {
  it('answers GET /health from an HTTP API payload 2.0 event', async () => {
    const result = await handler(httpApiEvent('/health'), context);

    expect(result.statusCode).toBe(200);
    expect(result.headers['content-type']).toContain('application/json');
    expect(healthResponseSchema.parse(JSON.parse(result.body))).toEqual({ status: 'ok' });
  });

  it('answers an unknown route with the localized 404 envelope', async () => {
    const result = await handler(httpApiEvent('/missing', { 'accept-language': 'pt-BR' }), context);

    expect(result.statusCode).toBe(404);
    expect(result.headers['content-language']).toBe('pt-BR');
    expect(errorEnvelopeSchema.parse(JSON.parse(result.body)).error.code).toBe('not_found');
  });

  it('carries a request id on success and on error responses', async () => {
    for (const path of ['/health', '/missing']) {
      const result = await handler(httpApiEvent(path), context);
      expect(result.headers['x-request-id']).toMatch(/^[0-9a-f-]{36}$/);
    }
  });

  it('keeps a valid incoming request id', async () => {
    const result = await handler(httpApiEvent('/health', { 'x-request-id': 'abc-123' }), context);

    expect(result.headers['x-request-id']).toBe('abc-123');
  });
});
