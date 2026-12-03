// Run in a child process by stdout.test.ts: invokes the real Lambda handler with
// the default logger, so the log line goes to the process stdout.
import { handler } from '../../src/lambda';
import { httpApiEvent } from '../fixtures/http-api-v2-event';

const result = await handler(
  httpApiEvent('/health?token=SENTINEL_QUERY_VALUE', { authorization: 'Bearer SENTINEL_TOKEN' }),
  { awsRequestId: 'lambda-invocation-id' } as never,
);

process.stderr.write(`${String(result.headers['x-request-id'])}\n`);
