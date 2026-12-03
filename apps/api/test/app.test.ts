import { errorEnvelopeSchema } from '@certlab/contracts/errors';
import { healthResponseSchema } from '@certlab/contracts/health';
import { describe, expect, it } from 'vitest';

import { createApp } from '../src/app';

const app = createApp();

describe('GET /health', () => {
  it('answers 200 with the liveness body', async () => {
    const response = await app.request('/health');

    expect(response.status).toBe(200);
    expect(response.headers.get('Content-Type')).toContain('application/json');
    const body: unknown = await response.json();
    expect(body).toEqual({ status: 'ok' });
    expect(healthResponseSchema.safeParse(body).success).toBe(true);
  });
});

describe('unknown route', () => {
  it('answers 404 with the error envelope', async () => {
    const response = await app.request('/does-not-exist');

    expect(response.status).toBe(404);
    expect(response.headers.get('Content-Type')).toContain('application/json');
    const body: unknown = await response.json();
    expect(errorEnvelopeSchema.safeParse(body).success).toBe(true);
    expect(body).toEqual({
      error: { code: 'not_found', message: 'The requested resource was not found.' },
    });
  });

  it('does not expose docs unless enabled', async () => {
    expect((await app.request('/docs')).status).toBe(404);
    expect((await app.request('/openapi.json')).status).toBe(404);
  });

  it.each([
    ['en', 'en', 'The requested resource was not found.'],
    ['pt-BR', 'pt-BR', 'O recurso solicitado não foi encontrado.'],
    ['pt-BR,pt;q=0.9,en;q=0.8', 'pt-BR', 'O recurso solicitado não foi encontrado.'],
    ['fr-FR', 'en', 'The requested resource was not found.'],
  ])('negotiates Accept-Language %j', async (acceptLanguage, language, message) => {
    const response = await app.request('/nope', { headers: { 'Accept-Language': acceptLanguage } });

    expect(response.status).toBe(404);
    expect(response.headers.get('Content-Language')).toBe(language);
    const body = errorEnvelopeSchema.parse(await response.json());
    expect(body.error.code).toBe('not_found');
    expect(body.error.message).toBe(message);
  });

  it('falls back to en without Accept-Language', async () => {
    const response = await app.request('/nope');

    expect(response.headers.get('Content-Language')).toBe('en');
    expect(response.headers.get('Vary')).toBe('Accept-Language');
  });

  it('keeps the same code in both languages', async () => {
    const en = errorEnvelopeSchema.parse(await (await app.request('/nope')).json());
    const pt = errorEnvelopeSchema.parse(
      await (await app.request('/nope', { headers: { 'Accept-Language': 'pt-BR' } })).json(),
    );

    expect(pt.error.code).toBe(en.error.code);
    expect(pt.error.message).not.toBe(en.error.message);
  });
});

describe('request id', () => {
  it('generates one for a request without it, on routes and not-found', async () => {
    for (const path of ['/health', '/nope']) {
      const id = (await app.request(path)).headers.get('X-Request-Id');
      expect(id).toMatch(/^[0-9a-f-]{36}$/);
    }
  });

  it('keeps a valid incoming id and replaces an invalid one', async () => {
    const kept = await app.request('/health', { headers: { 'X-Request-Id': 'abc-123' } });
    expect(kept.headers.get('X-Request-Id')).toBe('abc-123');

    const replaced = await app.request('/health', { headers: { 'X-Request-Id': 'bad id!' } });
    expect(replaced.headers.get('X-Request-Id')).not.toBe('bad id!');
  });
});
