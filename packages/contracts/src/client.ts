import { PROBLEM_CONTENT_TYPE, type Problem } from './problem';
import type { RouteContract, RouteInput, RouteOutput } from './route';

export class ApiError extends Error {
  readonly problem: Problem;
  constructor(problem: Problem) {
    super(problem.detail ?? problem.title);
    this.name = 'ApiError';
    this.problem = problem;
  }
  get code() {
    return this.problem.code;
  }
}

export interface ApiClientOptions {
  baseUrl: string;
  /** Identifies the calling app; sent as X-VG-Client (docs/06 §1). */
  client: 'customer' | 'owner' | 'admin';
  fetch?: typeof fetch;
  headers?: () => Record<string, string>;
}

/** Typed fetch client for the frontends. Validates nothing at runtime; the API does. */
export function createApiClient(options: ApiClientOptions) {
  const doFetch = options.fetch ?? fetch;

  return async function call<R extends RouteContract>(
    route: R,
    input: RouteInput<R> = {} as RouteInput<R>,
    init: { signal?: AbortSignal; idempotencyKey?: string } = {},
  ): Promise<RouteOutput<R>> {
    const { params, query, body } = input as {
      params?: Record<string, string>;
      query?: Record<string, unknown>;
      body?: unknown;
    };
    const path = route.path.replace(/\{(\w+)\}/g, (_, name: string) => {
      const value = params?.[name];
      if (value === undefined) throw new Error(`Missing path param ${name} for ${route.id}`);
      return encodeURIComponent(value);
    });
    const url = new URL(path, options.baseUrl);
    for (const [key, value] of Object.entries(query ?? {})) {
      if (value !== undefined && value !== null) url.searchParams.set(key, String(value));
    }

    const headers: Record<string, string> = {
      accept: 'application/json',
      'x-vg-client': options.client,
      ...options.headers?.(),
    };
    if (body !== undefined) headers['content-type'] = 'application/json';
    if (init.idempotencyKey) headers['idempotency-key'] = init.idempotencyKey;

    const res = await doFetch(url, {
      method: route.method,
      headers,
      credentials: 'include',
      body: body === undefined ? null : JSON.stringify(body),
      signal: init.signal ?? null,
    });

    if (!res.ok) {
      const isProblem = res.headers.get('content-type')?.includes(PROBLEM_CONTENT_TYPE);
      const problem: Problem = isProblem
        ? ((await res.json()) as Problem)
        : { type: 'about:blank', title: res.statusText, status: res.status, code: 'INTERNAL' };
      throw new ApiError(problem);
    }
    if (res.status === 204) return undefined as RouteOutput<R>;
    return (await res.json()) as RouteOutput<R>;
  };
}
