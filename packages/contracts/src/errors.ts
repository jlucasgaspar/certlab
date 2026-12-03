import { z } from 'zod';

/**
 * The one error shape of the API: `{ error: { code, message, details? } }`.
 *
 * `code` is stable and language independent; clients branch on it.
 * `message` is localized and meant for people, never for branching.
 */
export const errorEnvelopeSchema = z
  .object({
    error: z.object({
      code: z.string().min(1).meta({ description: 'Stable, language independent error code.' }),
      message: z.string().min(1).meta({
        description: 'Human readable message in the language stated by `Content-Language`.',
      }),
      details: z
        .record(z.string(), z.unknown())
        .optional()
        .meta({ description: 'Optional structured context.' }),
    }),
  })
  .meta({
    id: 'ErrorEnvelope',
    description: 'Error envelope shared by every error produced by the API.',
    example: { error: { code: 'not_found', message: 'The requested resource was not found.' } },
  });

export type ErrorEnvelope = z.infer<typeof errorEnvelopeSchema>;
