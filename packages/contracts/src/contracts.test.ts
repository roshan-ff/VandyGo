import { describe, expect, it, vi } from 'vitest';
import { ApiError, allRoutes, createApiClient, generateOpenApi, getHealth } from './index';

describe('openapi generation', () => {
  it('emits a 3.1 document with every route and the Problem schema', () => {
    const doc = generateOpenApi(allRoutes, { title: 't', version: '1', serverUrl: 'http://x' });
    expect(doc.openapi).toBe('3.1.0');
    expect(Object.keys(doc.paths)).toEqual(
      expect.arrayContaining(['/health', '/internal/cron/tick']),
    );
    expect(doc.components.schemas.Problem).toMatchObject({ type: 'object' });
    const health = doc.paths['/health']?.get as {
      parameters: { name: string; required: boolean }[];
    };
    expect(health.parameters).toEqual([expect.objectContaining({ name: 'deep', required: false })]);
  });
});

describe('typed client', () => {
  it('builds the URL, sends X-VG-Client and returns JSON', async () => {
    const fetchMock = vi.fn(async (..._args: unknown[]) =>
      Response.json({
        status: 'ok',
        service: 'api',
        version: 'x',
        time: 't',
        checks: { database: 'skipped' },
      }),
    );
    const call = createApiClient({
      baseUrl: 'http://api.test',
      client: 'customer',
      fetch: fetchMock as typeof fetch,
    });
    const res = await call(getHealth, { query: { deep: '1' } });
    expect(res.status).toBe('ok');
    const [url, init] = fetchMock.mock.calls[0] as [URL, RequestInit];
    expect(url.toString()).toBe('http://api.test/health?deep=1');
    expect((init.headers as Record<string, string>)['x-vg-client']).toBe('customer');
  });

  it('throws ApiError with the problem code', async () => {
    const fetchMock = vi.fn(
      async () =>
        new Response(
          JSON.stringify({ type: 'about:blank', title: 'Nope', status: 404, code: 'NOT_FOUND' }),
          {
            status: 404,
            headers: { 'content-type': 'application/problem+json' },
          },
        ),
    );
    const call = createApiClient({
      baseUrl: 'http://api.test',
      client: 'owner',
      fetch: fetchMock as typeof fetch,
    });
    await expect(call(getHealth)).rejects.toSatisfy(
      (e) => e instanceof ApiError && e.code === 'NOT_FOUND',
    );
  });
});
