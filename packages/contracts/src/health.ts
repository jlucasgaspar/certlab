import { z } from 'zod';

/** Liveness response of `GET /health`. */
export const healthResponseSchema = z
  .object({
    status: z.literal('ok'),
  })
  .meta({
    id: 'HealthResponse',
    description: 'Liveness response. The API process is up and able to answer requests.',
    example: { status: 'ok' },
  });

export type HealthResponse = z.infer<typeof healthResponseSchema>;
