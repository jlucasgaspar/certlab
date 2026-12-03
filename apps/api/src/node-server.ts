import { serve, type ServerType } from '@hono/node-server';
import type { AddressInfo } from 'node:net';

import { createApp } from './app';

export interface NodeServer {
  server: ServerType;
  port: number;
}

/** Starts the app on Node with the local docs enabled. Port 0 picks a free port. */
export function startNodeServer(port: number, hostname = '127.0.0.1'): Promise<NodeServer> {
  return new Promise((resolve) => {
    const server = serve(
      { fetch: createApp({ docs: true }).fetch, port, hostname },
      (info: AddressInfo) => {
        resolve({ server, port: info.port });
      },
    );
  });
}
