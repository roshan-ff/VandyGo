/**
 * Integration-test helpers. Tests run against TEST_DATABASE_URL (a superuser-ish
 * connection to a disposable database). CI provides it from a PostGIS service
 * container; locally use `docker compose up db` or a throwaway Supabase project.
 */
import { fileURLToPath } from 'node:url';
import postgres from 'postgres';
import { createDb } from './client';
import { MIGRATIONS_DIR, migrate } from './migrate';

export const TEST_DATABASE_URL = process.env.TEST_DATABASE_URL;
export const hasTestDb = Boolean(TEST_DATABASE_URL);
const ROLE_PASSWORD = 'vandygo_test_only';

export async function migrateTestDb() {
  const sql = postgres(TEST_DATABASE_URL!, { max: 1, onnotice: () => {} });
  try {
    const result = await migrate(sql, fileURLToPath(MIGRATIONS_DIR));
    for (const role of ['vandygo_api', 'vandygo_admin', 'vandygo_worker']) {
      await sql.unsafe(`alter role ${role} password '${ROLE_PASSWORD}'`);
    }
    return result;
  } finally {
    await sql.end();
  }
}

/** A connection as one of the application roles (to test grants and RLS for real). */
export function connectAs(role: 'vandygo_api' | 'vandygo_admin' | 'vandygo_worker') {
  const url = new URL(TEST_DATABASE_URL!);
  url.username = role;
  url.password = ROLE_PASSWORD;
  return createDb(url.toString(), { max: 1, applicationName: `test:${role}` });
}

export function connectSuper() {
  return postgres(TEST_DATABASE_URL!, { max: 1, onnotice: () => {} });
}
