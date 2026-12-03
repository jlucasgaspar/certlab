import { describe, expect, it } from 'vitest';

import { errorEnvelopeSchema } from '../src/errors';
import { healthResponseSchema } from '../src/health';

describe('healthResponseSchema', () => {
  it('accepts the liveness body', () => {
    expect(healthResponseSchema.safeParse({ status: 'ok' }).success).toBe(true);
  });

  it.each([{}, { status: 'down' }, { status: 1 }])('rejects %j', (body) => {
    expect(healthResponseSchema.safeParse(body).success).toBe(false);
  });
});

describe('errorEnvelopeSchema', () => {
  it('accepts an envelope with and without details', () => {
    expect(
      errorEnvelopeSchema.safeParse({ error: { code: 'not_found', message: 'Nope' } }).success,
    ).toBe(true);
    expect(
      errorEnvelopeSchema.safeParse({ error: { code: 'x', message: 'y', details: { field: 'a' } } })
        .success,
    ).toBe(true);
  });

  it.each([{}, { error: {} }, { error: { code: '', message: 'm' } }, { error: { code: 'c' } }])(
    'rejects %j',
    (body) => {
      expect(errorEnvelopeSchema.safeParse(body).success).toBe(false);
    },
  );
});
