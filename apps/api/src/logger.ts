import pino from 'pino';

/**
 * Structured JSON logs (Vercel captures stdout). PII is redacted at the logger,
 * so a careless `log.info({ body })` cannot leak phone numbers, OTPs or documents.
 */
export function createLogger(level: string, base: Record<string, unknown>) {
  return pino({
    level,
    base,
    timestamp: pino.stdTimeFunctions.isoTime,
    redact: {
      paths: [
        'req.headers.authorization',
        'req.headers.cookie',
        'res.headers["set-cookie"]',
        '*.phone',
        '*.phoneE164',
        '*.phone_e164',
        '*.otp',
        '*.code',
        '*.password',
        '*.token',
        '*.email',
        '*.licenceNumber',
        '*.documentNumber',
      ],
      censor: '[redacted]',
    },
  });
}

export type Logger = ReturnType<typeof createLogger>;
