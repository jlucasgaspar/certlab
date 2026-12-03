import { handle } from '@hono/aws-lambda';

import { createApp } from './app';

/** AWS Lambda entry point for an API Gateway HTTP API (payload format 2.0). */
export const handler = handle(createApp());
