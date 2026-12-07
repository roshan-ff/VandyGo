import { existsSync } from 'node:fs';
import { dirname, join } from 'node:path';

/**
 * Loads the monorepo root `.env` (found by walking up to pnpm-workspace.yaml) for local
 * scripts and the local dev server. Deployed environments use real env vars instead.
 */
export function loadRootEnv(from = process.cwd()): string | null {
  let dir = from;
  for (;;) {
    if (existsSync(join(dir, 'pnpm-workspace.yaml'))) {
      const file = join(dir, '.env');
      if (existsSync(file)) {
        process.loadEnvFile(file);
        return file;
      }
      return null;
    }
    const parent = dirname(dir);
    if (parent === dir) return null;
    dir = parent;
  }
}
