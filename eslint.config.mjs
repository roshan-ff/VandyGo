// @ts-check
// Architecture boundaries (VG-002) are enforced with core ESLint's
// `no-restricted-imports`, scoped per folder. This avoids depending on a plugin's
// config API for a rule this important. Run `pnpm lint`.
import tseslint from 'typescript-eslint';

const restrict = (paths, patterns, message) => ({
  'no-restricted-imports': [
    'error',
    {
      paths: paths.map((name) => ({ name, message })),
      patterns: patterns.map((group) => ({ group: [group], message })),
    },
  ],
});

export default tseslint.config(
  {
    ignores: [
      '**/node_modules/**',
      '**/dist/**',
      '**/.next/**',
      '**/.turbo/**',
      '**/next-env.d.ts',
      'docs/**',
      'apps/api/api/**',
    ],
  },
  ...tseslint.configs.recommended,
  {
    rules: {
      '@typescript-eslint/no-unused-vars': [
        'error',
        { argsIgnorePattern: '^_', varsIgnorePattern: '^_' },
      ],
      '@typescript-eslint/consistent-type-imports': 'error',
      'no-console': ['error', { allow: ['warn', 'error'] }],
    },
  },
  // Frontends never touch the domain layer or the database (no credentials in browsers/edge).
  {
    files: ['apps/customer/**', 'apps/owner/**', 'apps/admin/**'],
    rules: restrict(
      ['@vandygo/core', '@vandygo/database', '@vandygo/notifications', 'postgres', 'drizzle-orm'],
      ['@vandygo/core/*', '@vandygo/database/*', 'drizzle-orm/*'],
      'Frontends talk to the API only. Import from @vandygo/contracts or @vandygo/ui.',
    ),
  },
  // The domain layer is framework-free.
  {
    files: ['packages/core/**'],
    rules: restrict(
      ['next', 'react', 'react-dom', 'hono', '@vandygo/ui'],
      ['next/*', 'react/*', 'hono/*', '@hono/*'],
      'packages/core must stay framework-free (no HTTP, no UI).',
    ),
  },
  // Contracts are shared with browsers: zod only.
  {
    files: ['packages/contracts/**'],
    rules: restrict(
      ['@vandygo/core', '@vandygo/database', 'postgres', 'drizzle-orm', 'hono'],
      ['@vandygo/database/*', 'drizzle-orm/*'],
      'packages/contracts is shipped to browsers; keep it to zod schemas and types.',
    ),
  },
  // UI is presentation only.
  {
    files: ['packages/ui/**'],
    rules: restrict(
      ['@vandygo/core', '@vandygo/database', '@vandygo/contracts'],
      [],
      'packages/ui must not depend on app or domain packages.',
    ),
  },
  // Scripts and the local dev server may log to the console.
  {
    files: ['**/scripts/**', 'apps/api/src/server.ts', 'e2e/**'],
    rules: { 'no-console': 'off' },
  },
);
