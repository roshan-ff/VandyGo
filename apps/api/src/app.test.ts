import { describe, expect, it, vi } from 'vitest';
import { DomainError } from '@vandygo/core';
import { createApp } from './app';
import { loadEnv } from './env';
import { createLogger } from './logger';

const logger = createLogger('silent', {});
const make = (overrides: Record<string, string> = {}) =>
  createApp({ env: loadEnv({ APP_ENV: 'test', ...overrides }), logger, db: null });

describe('api app', () => {
  it('GET /health returns liveness without touching the database', async () => {
    const res = await make().request('/health');
    expect(res.status).toBe(200);
    expect(res.headers.get('x-request-id')).toMatch(/[0-9a-f-]{36}/);
    expect(res.headers.get('cache-control')).toBe('no-store');
    expect(await res.json()).toMatchObject({
      status: 'ok',
      service: 'api',
      checks: { database: 'skipped' },
    });
  });

  it('GET /health?deep=1 is 503 when the database is unavailable', async () => {
    const res = await make().request('/health?deep=1');
    expect(res.status).toBe(503);
    expect(await res.json()).toMatchObject({ status: 'degraded', checks: { database: 'error' } });
  });

  it('reports the right service name per deployment', async () => {
    const res = await make({ ROUTES: 'admin' }).request('/health');
    expect(await res.json()).toMatchObject({ service: 'admin-api' });
  });

  it('keeps a valid incoming request id and replaces an invalid one', async () => {
    const ok = await make().request('/health', { headers: { 'x-request-id': 'abc12345-req' } });
    expect(ok.headers.get('x-request-id')).toBe('abc12345-req');
    const bad = await make().request('/health', { headers: { 'x-request-id': '<script>' } });
    expect(bad.headers.get('x-request-id')).not.toBe('<script>');
  });

  it('unknown routes return RFC 9457 problem+json', async () => {
    const res = await make().request('/v1/nope');
    expect(res.status).toBe(404);
    expect(res.headers.get('content-type')).toContain('application/problem+json');
    expect(await res.json()).toMatchObject({
      status: 404,
      code: 'NOT_FOUND',
      instance: '/v1/nope',
    });
  });

  it('invalid query parameters return VALIDATION_FAILED with field errors', async () => {
    const res = await make().request('/health?deep=yes');
    expect(res.status).toBe(422);
    const body = (await res.json()) as { code: string; errors: { path: string }[] };
    expect(body.code).toBe('VALIDATION_FAILED');
    expect(body.errors[0]?.path).toBe('deep');
  });

  it('maps domain errors and hides internal ones, reporting only server faults', async () => {
    const capture = vi.fn();
    const app = createApp({
      env: loadEnv({ APP_ENV: 'test' }),
      logger,
      db: null,
      captureException: capture,
    });
    app.get('/boom-domain', () => {
      throw new DomainError('PRICE_CHANGED', 'The price changed.', 409);
    });
    app.get('/boom', () => {
      throw new Error('secret connection string leaked');
    });
    const domain = await app.request('/boom-domain');
    expect(domain.status).toBe(409);
    expect(await domain.json()).toMatchObject({ code: 'PRICE_CHANGED' });
    const internal = await app.request('/boom');
    expect(internal.status).toBe(500);
    expect(await internal.text()).not.toContain('secret');
    expect(capture).toHaveBeenCalledTimes(1);
  });

  it('CORS allows only configured origins, with credentials', async () => {
    const app = make({ CORS_ALLOWED_ORIGINS: 'https://vandygo.com,https://owners.vandygo.com' });
    const ok = await app.request('/health', { headers: { origin: 'https://owners.vandygo.com' } });
    expect(ok.headers.get('access-control-allow-origin')).toBe('https://owners.vandygo.com');
    expect(ok.headers.get('access-control-allow-credentials')).toBe('true');
    const evil = await app.request('/health', { headers: { origin: 'https://evil.example' } });
    expect(evil.headers.get('access-control-allow-origin')).toBeNull();
  });

  describe('jobs deployment', () => {
    const secret = 'x'.repeat(40);
    const jobs = () => make({ ROUTES: 'jobs', CRON_SECRET: secret });

    it('cron tick requires the bearer secret', async () => {
      expect((await jobs().request('/internal/cron/tick')).status).toBe(401);
      const wrong = await jobs().request('/internal/cron/tick', {
        headers: { authorization: 'Bearer nope' },
      });
      expect(wrong.status).toBe(401);
    });

    it('cron tick runs tasks with the right secret', async () => {
      const res = await jobs().request('/internal/cron/tick', {
        headers: { authorization: `Bearer ${secret}` },
      });
      expect(res.status).toBe(200);
      expect(await res.json()).toMatchObject({
        ok: true,
        tasks: [{ name: 'heartbeat', result: 'no-database' }],
      });
    });

    it('cron routes do not exist on the public deployment', async () => {
      const res = await make().request('/internal/cron/tick', {
        headers: { authorization: `Bearer ${secret}` },
      });
      expect(res.status).toBe(404);
    });
  });

  it('refuses to boot a deployed jobs project without a strong CRON_SECRET', () => {
    expect(() =>
      loadEnv({ APP_ENV: 'production', ROUTES: 'jobs', DATABASE_URL_WORKER: 'postgres://x' }),
    ).toThrow(/CRON_SECRET/);
  });
});
