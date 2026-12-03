import { healthResponseSchema } from '@certlab/contracts/health';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';

import { startNodeServer, type NodeServer } from '../src/node-server';

let running: NodeServer;

beforeAll(async () => {
  running = await startNodeServer(0);
});

afterAll(() => {
  running.server.close();
});

describe('Node server', () => {
  it('answers GET /health on localhost', async () => {
    const response = await fetch(`http://localhost:${String(running.port)}/health`);

    expect(response.status).toBe(200);
    expect(response.headers.get('Content-Type')).toContain('application/json');
    expect(healthResponseSchema.parse(await response.json())).toEqual({ status: 'ok' });
  });

  it('serves the local Swagger UI', async () => {
    const response = await fetch(`http://localhost:${String(running.port)}/docs`);

    expect(response.status).toBe(200);
  });
});
