import { timingSafeEqual } from 'node:crypto';
import { getHealth, runCronTick } from '@vandygo/contracts';
import type { Database } from '@vandygo/database';
import { sql } from '@vandygo/database';
import { Hono } from 'hono';
import { cors } from 'hono/cors';
import { secureHeaders } from 'hono/secure-headers';
import { SERVICE_NAME, type Env } from './env';
import type { Logger } from './logger';
import { problem, toProblem } from './problem';

export interface AppDeps {
  env: Env;
  logger: Logger;
  /** Null when no database is configured (local smoke runs, unit tests). */
  db: Database | null;
  captureException?: (err: unknown, context: Record<string, unknown>) => void;
  version?: string;
}

export type AppEnv = {
  Variables: { requestId: string; log: Logger };
};

const REQUEST_ID = /^[A-Za-z0-9._-]{8,64}$/;

export function createApp(deps: AppDeps) {
  const { env, logger, db } = deps;
  const service = SERVICE_NAME[env.ROUTES];
  const version = deps.version ?? env.VERCEL_GIT_COMMIT_SHA?.slice(0, 7) ?? 'dev';
  const app = new Hono<AppEnv>();

  // 1. Request id + per-request logger + access log.
  app.use('*', async (c, next) => {
    const incoming = c.req.header('x-request-id');
    const requestId = incoming && REQUEST_ID.test(incoming) ? incoming : crypto.randomUUID();
    const log = logger.child({ requestId });
    c.set('requestId', requestId);
    c.set('log', log);
    const started = performance.now();
    await next();
    c.header('x-request-id', requestId);
    log.info(
      {
        method: c.req.method,
        path: c.req.path,
        status: c.res.status,
        ms: Math.round(performance.now() - started),
      },
      'request',
    );
  });

  // 2. Security headers; the API serves JSON only.
  app.use('*', secureHeaders({ crossOriginResourcePolicy: 'same-site' }));

  // 3. CORS: exact origins only, credentials allowed (cookie sessions). Not on the jobs host.
  if (env.ROUTES !== 'jobs') {
    const allowed = new Set(
      env.CORS_ALLOWED_ORIGINS.split(',')
        .map((o) => o.trim())
        .filter(Boolean),
    );
    app.use(
      '*',
      cors({
        origin: (origin) => (allowed.has(origin) ? origin : null),
        credentials: true,
        allowHeaders: ['content-type', 'idempotency-key', 'x-vg-client', 'x-request-id'],
        exposeHeaders: ['x-request-id'],
        maxAge: 600,
      }),
    );
  }

  // Health: liveness by default, readiness (DB round trip) with ?deep=1.
  app.get(getHealth.path, async (c) => {
    const query = getHealth.query.parse(c.req.query());
    let database: 'ok' | 'error' | 'skipped' = 'skipped';
    if (query.deep === '1') {
      database = 'error';
      if (db) {
        try {
          await db.execute(sql`select 1`);
          database = 'ok';
        } catch (err) {
          c.get('log').error({ err }, 'health: database check failed');
        }
      }
    }
    const body = getHealth.response.parse({
      status: database === 'error' ? 'degraded' : 'ok',
      service,
      version,
      time: new Date().toISOString(),
      checks: { database },
    });
    c.header('cache-control', 'no-store');
    return c.json(body, database === 'error' ? 503 : 200);
  });

  if (env.ROUTES === 'public') {
    // M1+: app.route('/v1/public', publicRoutes); app.route('/v1/me', meRoutes); app.route('/v1/owner', ownerRoutes)
  }
  if (env.ROUTES === 'admin') {
    // M1+: app.route('/v1/admin', adminRoutes) (audience=admin, MFA verified)
  }
  if (env.ROUTES === 'jobs') {
    mountCron(app, deps);
  }

  app.notFound((c) => problem(c, 404, 'NOT_FOUND', `No route for ${c.req.method} ${c.req.path}`));

  app.onError((err, c) => {
    const { response, serverFault } = toProblem(c, err);
    if (serverFault) {
      c.get('log')?.error({ err }, 'unhandled error');
      deps.captureException?.(err, { requestId: c.get('requestId'), path: c.req.path });
    }
    return response;
  });

  return app;
}

function bearerMatches(header: string | undefined, secret: string | undefined): boolean {
  if (!secret || !header?.startsWith('Bearer ')) return false;
  const a = Buffer.from(header.slice(7));
  const b = Buffer.from(secret);
  return a.length === b.length && timingSafeEqual(a, b);
}

/**
 * Vercel Cron calls GET /internal/cron/tick every minute with `Authorization: Bearer CRON_SECRET`.
 * M0: heartbeat + DB round trip. M4 adds: drain vg.jobs, expiry fallbacks, reminders (VG-054).
 */
function mountCron(app: Hono<AppEnv>, deps: AppDeps) {
  app.get(runCronTick.path, async (c) => {
    const isLocal = deps.env.APP_ENV === 'local' || deps.env.APP_ENV === 'test';
    if (
      !bearerMatches(c.req.header('authorization'), deps.env.CRON_SECRET) &&
      !(isLocal && !deps.env.CRON_SECRET)
    ) {
      return problem(c, 401, 'UNAUTHENTICATED', 'Cron secret required.');
    }
    const tasks: { name: string; ms: number; result: unknown }[] = [];
    const run = async (name: string, fn: () => Promise<unknown>) => {
      const started = performance.now();
      const result = await fn();
      tasks.push({ name, ms: Math.round(performance.now() - started), result });
    };
    await run('heartbeat', async () => {
      if (!deps.db) return 'no-database';
      const rows = await deps.db.execute<{ now: string }>(sql`select now()::text as now`);
      return rows[0]?.now ?? null;
    });
    c.get('log').info({ tasks }, 'cron tick');
    return c.json(runCronTick.response.parse({ ok: true, ranAt: new Date().toISOString(), tasks }));
  });
}
