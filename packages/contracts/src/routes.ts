import { z } from 'zod';
import { defineRoute } from './route';

export const HealthResponse = z.object({
  status: z.enum(['ok', 'degraded']),
  service: z.enum(['api', 'admin-api', 'jobs']),
  version: z.string(),
  time: z.string().describe('Server time, ISO 8601 UTC'),
  checks: z
    .object({ database: z.enum(['ok', 'error', 'skipped']) })
    .describe('Dependency checks; database is checked only with ?deep=1'),
});
export type HealthResponse = z.infer<typeof HealthResponse>;

export const getHealth = defineRoute({
  id: 'getHealth',
  method: 'GET',
  path: '/health',
  host: 'api',
  summary: 'Liveness, and readiness with ?deep=1',
  tags: ['ops'],
  query: z.object({ deep: z.enum(['0', '1']).optional() }),
  response: HealthResponse,
});

export const CronTickResponse = z.object({
  ok: z.literal(true),
  ranAt: z.string(),
  tasks: z.array(z.object({ name: z.string(), ms: z.number(), result: z.unknown() })),
});

export const runCronTick = defineRoute({
  id: 'runCronTick',
  method: 'GET',
  path: '/internal/cron/tick',
  host: 'jobs',
  summary: 'Called by Vercel Cron every minute (Authorization: Bearer CRON_SECRET)',
  tags: ['internal'],
  response: CronTickResponse,
});

/** Every route contract, for OpenAPI generation. Add new routes here. */
export const allRoutes = [getHealth, runCronTick] as const;
