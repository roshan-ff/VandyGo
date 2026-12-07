import type { z } from 'zod';

export type HttpMethod = 'GET' | 'POST' | 'PUT' | 'PATCH' | 'DELETE';

/**
 * A typed route contract shared by the API (validation) and the frontends (client).
 * `path` uses OpenAPI-style params: /v1/owner/businesses/{businessId}.
 */
export interface RouteContract {
  id: string;
  method: HttpMethod;
  path: string;
  host: 'api' | 'admin-api' | 'jobs';
  summary: string;
  tags: readonly string[];
  params?: z.ZodType;
  query?: z.ZodType;
  body?: z.ZodType;
  response: z.ZodType;
  successStatus?: number;
}

/** Keeps the literal shape of the route, so the client knows which inputs exist. */
export function defineRoute<const R extends RouteContract>(route: R): R {
  return route;
}

type Field<R, K extends 'params' | 'query' | 'body'> = R extends {
  [P in K]: infer S extends z.ZodType;
}
  ? S
  : never;

type Part<R, K extends 'params' | 'query' | 'body', Optional extends boolean> = [
  Field<R, K>,
] extends [never]
  ? unknown
  : Optional extends true
    ? { [P in K]?: z.input<Field<R, K>> }
    : { [P in K]: z.input<Field<R, K>> };

export type RouteInput<R extends RouteContract> = Part<R, 'params', false> &
  Part<R, 'query', true> &
  Part<R, 'body', false>;

export type RouteOutput<R extends RouteContract> = z.output<R['response']>;
