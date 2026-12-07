import { handle } from '@hono/vercel';
import { bootstrap } from './bootstrap';

// Created once per function instance and reused across invocations (Fluid compute).
const { app } = bootstrap();
const handler = handle(app);

// Vercel Node.js runtime, Web-standard signature: one handler for every method.
export const GET = handler;
export const POST = handler;
export const PUT = handler;
export const PATCH = handler;
export const DELETE = handler;
export const OPTIONS = handler;
export const HEAD = handler;
export default { fetch: handler };
