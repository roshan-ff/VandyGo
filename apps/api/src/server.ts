/**
 * Local development server. Starts all three deployments in one process, each with its
 * own role and port, mirroring production: api :4000, admin-api :4001, jobs :4002.
 * Set ROUTES_ONLY=public|admin|jobs to start just one.
 */
import { serve } from '@hono/node-server';
import { loadRootEnv } from '@vandygo/database';
import { bootstrap } from './bootstrap';

loadRootEnv();

const PORTS = { public: 4000, admin: 4001, jobs: 4002 } as const;
const only = process.env.ROUTES_ONLY as keyof typeof PORTS | undefined;
const selected = only ? [only] : (Object.keys(PORTS) as (keyof typeof PORTS)[]);

for (const routes of selected) {
  const { app, logger } = bootstrap({ ROUTES: routes, DATABASE_POOL_MAX: '5' });
  serve({ fetch: app.fetch, port: PORTS[routes] }, (info) => {
    logger.info(`listening on http://localhost:${info.port}`);
  });
}
