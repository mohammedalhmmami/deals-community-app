/** Structured JSON logger — one line per event, no secrets. */
export type LogLevel = 'info' | 'warn' | 'error' | 'debug';

function write(level: LogLevel, msg: string, meta: Record<string, unknown> = {}): void {
  const line = JSON.stringify({
    ts: new Date().toISOString(),
    level,
    msg,
    ...meta,
  });
  if (level === 'error') console.error(line);
  else console.log(line);
}

export const logger = {
  info: (msg: string, meta: Record<string, unknown> = {}) => write('info', msg, meta),
  warn: (msg: string, meta: Record<string, unknown> = {}) => write('warn', msg, meta),
  error: (msg: string, meta: Record<string, unknown> = {}) => write('error', msg, meta),
  debug: (msg: string, meta: Record<string, unknown> = {}) => {
    if (process.env.NODE_ENV !== 'production') write('debug', msg, meta);
  },
};
