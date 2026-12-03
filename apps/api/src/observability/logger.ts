import pino, { type DestinationStream, type Logger } from 'pino';

export type { Logger } from 'pino';

export interface LoggerOptions {
  /** Defaults to the `LOG_LEVEL` environment variable, then `info`. */
  level?: string;
  /** Defaults to stdout (file descriptor 1). */
  destination?: DestinationStream;
}

/**
 * Creates the application logger. It writes one JSON object per line to
 * stdout (file descriptor 1) with no transport and no worker thread, so it
 * works unchanged in the single file Lambda bundle and in the Node server.
 * Tests pass a `destination` to capture the lines.
 */
export function createLogger({ level, destination }: LoggerOptions = {}): Logger {
  return pino(
    {
      level: level ?? process.env.LOG_LEVEL ?? 'info',
      // `base: null` drops pid and hostname; the log group already identifies the function.
      base: null,
      timestamp: pino.stdTimeFunctions.isoTime,
      formatters: {
        // Text level (`"info"`) instead of the numeric default, which is easier to filter in CloudWatch.
        level: (label) => ({ level: label }),
      },
    },
    destination ?? pino.destination(1),
  );
}
