import { createHash } from 'node:crypto';
import { readdir, readFile } from 'node:fs/promises';
import { join } from 'node:path';
import type { Sql } from 'postgres';

export interface MigrationFile {
  version: string;
  name: string;
  sql: string;
  checksum: string;
}

export interface MigrationResult {
  applied: string[];
  skipped: string[];
}

const LOCK_KEY = 7_420_119; // arbitrary, constant advisory-lock key for migrations

export async function loadMigrations(dir: string): Promise<MigrationFile[]> {
  const files = (await readdir(dir)).filter((f) => /^\d{4}_[\w-]+\.sql$/.test(f)).sort();
  return Promise.all(
    files.map(async (name) => {
      const sql = await readFile(join(dir, name), 'utf8');
      return {
        version: name.slice(0, 4),
        name,
        sql,
        checksum: createHash('sha256').update(sql.replace(/\r\n/g, '\n')).digest('hex'),
      };
    }),
  );
}

/**
 * Applies pending migrations in order, each in its own transaction.
 * - Uses a session advisory lock, so run it over a direct/session connection (port 5432).
 * - Applied migrations are immutable: a changed checksum aborts the run.
 */
export async function migrate(
  sql: Sql,
  dir: string,
  log: (line: string) => void = () => {},
): Promise<MigrationResult> {
  const migrations = await loadMigrations(dir);
  const result: MigrationResult = { applied: [], skipped: [] };

  await sql`select pg_advisory_lock(${LOCK_KEY})`;
  try {
    await sql`create schema if not exists vg_meta`;
    await sql`
      create table if not exists vg_meta.schema_migrations (
        version    text primary key,
        name       text not null,
        checksum   text not null,
        applied_at timestamptz not null default now()
      )`;
    const rows = await sql<{ version: string; checksum: string }[]>`
      select version, checksum from vg_meta.schema_migrations`;
    const applied = new Map(rows.map((r) => [r.version, r.checksum]));

    for (const m of migrations) {
      const existing = applied.get(m.version);
      if (existing) {
        if (existing !== m.checksum) {
          throw new Error(
            `Migration ${m.name} was changed after being applied. Add a new migration instead.`,
          );
        }
        result.skipped.push(m.name);
        continue;
      }
      log(`applying ${m.name}`);
      await sql.begin(async (tx) => {
        await tx.unsafe('set local search_path = vg, extensions, public');
        await tx.unsafe(m.sql).simple(); // multi-statement file: simple protocol
        await tx`
          insert into vg_meta.schema_migrations (version, name, checksum)
          values (${m.version}, ${m.name}, ${m.checksum})`;
      });
      result.applied.push(m.name);
    }
  } finally {
    await sql`select pg_advisory_unlock(${LOCK_KEY})`;
  }
  return result;
}

export const MIGRATIONS_DIR = new URL('../migrations', import.meta.url);
