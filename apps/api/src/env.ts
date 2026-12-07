import { z } from 'zod';

const bool = z
  .enum(['true', 'false', '1', '0'])
  .optional()
  .transform((v) => v === 'true' || v === '1');

export const Routes = z.enum(['public', 'admin', 'jobs']);
export type Routes = z.infer<typeof Routes>;

const EnvSchema = z
  .object({
    APP_ENV: z.enum(['local', 'test', 'staging', 'production']).default('local'),
    ROUTES: Routes.default('public'),
    LOG_LEVEL: z
      .enum(['fatal', 'error', 'warn', 'info', 'debug', 'trace', 'silent'])
      .default('info'),
    DATABASE_URL_API: z.string().optional(),
    DATABASE_URL_ADMIN: z.string().optional(),
    DATABASE_URL_WORKER: z.string().optional(),
    DATABASE_SSL: bool,
    DATABASE_PREPARE: bool,
    DATABASE_POOL_MAX: z.coerce.number().int().min(1).max(20).default(1),
    CORS_ALLOWED_ORIGINS: z.string().default(''),
    CRON_SECRET: z.string().optional(),
    SENTRY_DSN: z.string().optional(),
    VERCEL_GIT_COMMIT_SHA: z.string().optional(),
  })
  .superRefine((env, ctx) => {
    const deployed = env.APP_ENV === 'staging' || env.APP_ENV === 'production';
    if (deployed && env.ROUTES === 'jobs' && (!env.CRON_SECRET || env.CRON_SECRET.length < 32)) {
      ctx.addIssue({
        code: 'custom',
        path: ['CRON_SECRET'],
        message: 'required (≥32 chars) for jobs',
      });
    }
    if (deployed && !databaseUrlFor(env)) {
      ctx.addIssue({
        code: 'custom',
        path: ['DATABASE_URL_*'],
        message: `missing for ROUTES=${env.ROUTES}`,
      });
    }
  });

export type Env = z.infer<typeof EnvSchema>;

/** Each deployment connects as its own least-privilege role (docs/07 §5). */
export function databaseUrlFor(
  env: Pick<Env, 'ROUTES' | 'DATABASE_URL_API' | 'DATABASE_URL_ADMIN' | 'DATABASE_URL_WORKER'>,
) {
  switch (env.ROUTES) {
    case 'public':
      return env.DATABASE_URL_API;
    case 'admin':
      return env.DATABASE_URL_ADMIN;
    case 'jobs':
      return env.DATABASE_URL_WORKER;
  }
}

export function loadEnv(source: Record<string, string | undefined> = process.env): Env {
  const parsed = EnvSchema.safeParse(source);
  if (!parsed.success) {
    const issues = parsed.error.issues.map((i) => `${i.path.join('.')}: ${i.message}`).join('; ');
    throw new Error(`Invalid environment: ${issues}`);
  }
  return parsed.data;
}

export const SERVICE_NAME = { public: 'api', admin: 'admin-api', jobs: 'jobs' } as const;
