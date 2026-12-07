import { defineConfig } from 'tsup';

// Workspace packages ship TypeScript source, so they are bundled in.
// Third-party dependencies stay external; Vercel traces them from node_modules.
export default defineConfig({
  entry: { vercel: 'src/vercel.ts', server: 'src/server.ts' },
  format: ['esm'],
  platform: 'node',
  target: 'node22',
  sourcemap: true,
  clean: true,
  noExternal: [/^@vandygo\//],
});
