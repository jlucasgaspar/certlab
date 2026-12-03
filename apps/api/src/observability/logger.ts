import pino, { type DestinationStream, type Logger } from 'pino';

const fallbackLevel = 'info';

/** A level pino accepts (including `silent`); anything else, such as a typo in `LOG_LEVEL`, is ignored. */
function validLevel(value: string | undefined): string {
  return value !== undefined && (value === 'silent' || value in pino.levels.values)
    ? value
    : fallbackLevel;
}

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
 * can be bundled into one file. pino is CommonJS: an ESM bundle needs a
 * `createRequire` banner, which the Lambda build (LAB-33) provides.
 * An invalid level falls back to `info` instead of crashing at startup.
 * Tests pass a `destination` to capture the lines.
 */
export function createLogger({ level, destination }: LoggerOptions = {}): Logger {
  return pino(
    {
      level: validLevel(level ?? process.env.LOG_LEVEL),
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
