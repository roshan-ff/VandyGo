// Vercel Function entry point. The real app is bundled into dist/ by `tsup`.
// One codebase, three Vercel projects: ROUTES=public | admin | jobs (docs/18 §3.2).
export { default, GET, POST, PUT, PATCH, DELETE, OPTIONS, HEAD } from '../dist/vercel.js';
