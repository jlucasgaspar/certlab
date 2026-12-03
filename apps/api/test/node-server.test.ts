import { healthResponseSchema } from '@certlab/contracts/health';
import { createServer } from 'node:net';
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

  it('rejects the startup promise when the port is already in use', async () => {
    const occupier = createServer();
    await new Promise<void>((resolve) => occupier.listen(0, '127.0.0.1', resolve));
    const address = occupier.address();
    const busyPort = typeof address === 'object' && address !== null ? address.port : 0;

    try {
      await expect(startNodeServer(busyPort)).rejects.toMatchObject({ code: 'EADDRINUSE' });
    } finally {
      await new Promise((resolve) => occupier.close(resolve));
    }
  });
});
