import * as Sentry from '@sentry/node';
import { createDb } from '@vandygo/database';
import { createApp } from './app';
import { databaseUrlFor, loadEnv, SERVICE_NAME, type Env } from './env';
import { createLogger } from './logger';

/** Builds a fully wired app for one ROUTES value. Shared by the Vercel and local entry points. */
export function bootstrap(overrides: Partial<Record<keyof Env, string>> = {}) {
  const env = loadEnv({ ...process.env, ...overrides });
  const service = SERVICE_NAME[env.ROUTES];
  const logger = createLogger(env.LOG_LEVEL, { service, env: env.APP_ENV });

  if (env.SENTRY_DSN) {
    Sentry.init({
      dsn: env.SENTRY_DSN,
      environment: env.APP_ENV,
      release: env.VERCEL_GIT_COMMIT_SHA,
      // PII is not sent by default (sendDefaultPii is off); keep it that way.
      tracesSampleRate: 0,
    });
  }

  const url = databaseUrlFor(env);
  const database = url
    ? createDb(url, {
        max: env.DATABASE_POOL_MAX,
        prepare: env.DATABASE_PREPARE,
        ssl: env.DATABASE_SSL,
        applicationName: `vandygo-${service}`,
      })
    : null;
  if (!database) logger.warn('no database URL configured; DB-backed routes will fail');

  const app = createApp({
    env,
    logger,
    db: database?.db ?? null,
    captureException: env.SENTRY_DSN
      ? (err, context) => Sentry.captureException(err, { extra: context })
      : undefined,
  });
  return { app, env, logger, close: async () => database?.close() };
}
