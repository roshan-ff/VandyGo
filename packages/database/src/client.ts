import { drizzle } from 'drizzle-orm/postgres-js';
import postgres from 'postgres';
import * as schema from './schema/index';

export interface DbOptions {
  /** Connections per process. Use 1 on Vercel functions (the pooler multiplexes). */
  max?: number;
  /** Must be false behind the Supavisor transaction pooler (port 6543). */
  prepare?: boolean;
  ssl?: boolean;
  applicationName?: string;
}

export function createDb(url: string, options: DbOptions = {}) {
  const client = postgres(url, {
    max: options.max ?? 1,
    prepare: options.prepare ?? false,
    ssl: options.ssl ? 'require' : false,
    idle_timeout: 20,
    connect_timeout: 10,
    connection: { application_name: options.applicationName ?? 'vandygo' },
    onnotice: () => {},
  });
  const db = drizzle(client, { schema });
  return { db, client, close: () => client.end({ timeout: 5 }) };
}

export type Database = ReturnType<typeof createDb>['db'];
export type Transaction = Parameters<Parameters<Database['transaction']>[0]>[0];
