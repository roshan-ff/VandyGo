import { fileURLToPath } from 'node:url';
import postgres from 'postgres';
import { loadRootEnv } from '../src/env-file';
import { loadMigrations, migrate, MIGRATIONS_DIR } from '../src/migrate';

loadRootEnv();

const url = process.env.DATABASE_URL_MIGRATOR;
if (!url) {
  console.error('DATABASE_URL_MIGRATOR is not set (use the direct/session connection, port 5432).');
  process.exit(1);
}
const dir = fileURLToPath(MIGRATIONS_DIR);
const command = process.argv[2] ?? 'up';
const sql = postgres(url, {
  max: 1,
  ssl: process.env.DATABASE_SSL === 'true' ? 'require' : false,
  onnotice: (n) => console.log(`  notice: ${n.message}`),
});

try {
  if (command === 'status') {
    const files = await loadMigrations(dir);
    const rows = await sql<{ version: string; applied_at: Date }[]>`
      select version, applied_at from vg_meta.schema_migrations`.catch(() => []);
    const applied = new Map(rows.map((r) => [r.version, r.applied_at]));
    for (const f of files) {
      const at = applied.get(f.version);
      console.log(`${at ? '✔' : '·'} ${f.name}${at ? `  (${at.toISOString()})` : '  pending'}`);
    }
  } else {
    const result = await migrate(sql, dir, (line) => console.log(line));
    console.log(`done: ${result.applied.length} applied, ${result.skipped.length} already applied`);
  }
} catch (err) {
  console.error(err instanceof Error ? err.message : err);
  process.exitCode = 1;
} finally {
  await sql.end({ timeout: 5 });
}
