import type { ErrorEnvelope } from '@certlab/contracts/errors';
import type { Context } from 'hono';
import type { ContentfulStatusCode } from 'hono/utils/http-status';

import { negotiateLanguage, type SupportedLanguage } from './language';

export const errorMessages = {
  not_found: {
    en: 'The requested resource was not found.',
    'pt-BR': 'O recurso solicitado não foi encontrado.',
  },
  internal_error: {
    en: 'An unexpected error occurred.',
    'pt-BR': 'Ocorreu um erro inesperado.',
  },
} as const satisfies Record<string, Record<SupportedLanguage, string>>;

export type ErrorCode = keyof typeof errorMessages;

/**
 * Builds the API error response for any error the application produces.
 * The `code` is the same in every language; `message` follows
 * `Accept-Language`, and `Content-Language` states what was delivered.
 */
export function errorResponse(
  c: Context,
  status: ContentfulStatusCode,
  code: ErrorCode,
  details?: Record<string, unknown>,
): Response {
  const language = negotiateLanguage(c.req.header('Accept-Language'));
  const body: ErrorEnvelope = {
    error: {
      code,
      message: errorMessages[code][language],
      ...(details === undefined ? {} : { details }),
    },
  };

  c.header('Content-Language', language);
  c.header('Vary', 'Accept-Language');
  return c.json(body, status);
}
