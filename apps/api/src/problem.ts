import { DomainError } from '@vandygo/core';
import { PROBLEM_CONTENT_TYPE, type Problem } from '@vandygo/contracts';
import type { Context } from 'hono';
import { HTTPException } from 'hono/http-exception';
import type { ContentfulStatusCode } from 'hono/utils/http-status';
import { ZodError } from 'zod';

const TITLES: Record<number, string> = {
  400: 'Bad request',
  401: 'Authentication required',
  403: 'Forbidden',
  404: 'Not found',
  405: 'Method not allowed',
  409: 'Conflict',
  422: 'Unprocessable request',
  429: 'Too many requests',
  500: 'Internal error',
  503: 'Service unavailable',
};

const CODES: Record<number, string> = {
  400: 'BAD_REQUEST',
  401: 'UNAUTHENTICATED',
  403: 'FORBIDDEN',
  404: 'NOT_FOUND',
  405: 'METHOD_NOT_ALLOWED',
  409: 'CONFLICT',
  429: 'RATE_LIMITED',
  503: 'SERVICE_UNAVAILABLE',
};

export function problem(
  c: Context,
  status: number,
  code: string,
  detail?: string,
  extra: Partial<Problem> = {},
) {
  const body: Problem = {
    type: `https://docs.vandygo.com/errors/${code.toLowerCase().replace(/_/g, '-')}`,
    title: TITLES[status] ?? 'Error',
    status,
    code,
    ...(detail ? { detail } : {}),
    instance: c.req.path,
    requestId: c.get('requestId'),
    ...extra,
  };
  return c.body(JSON.stringify(body), status as ContentfulStatusCode, {
    'content-type': PROBLEM_CONTENT_TYPE,
  });
}

/** Maps any thrown error to RFC 9457 problem+json. Returns whether it was a server fault. */
export function toProblem(c: Context, err: unknown): { response: Response; serverFault: boolean } {
  if (err instanceof ZodError) {
    const errors = err.issues.map((i) => ({ path: i.path.join('.'), message: i.message }));
    return {
      response: problem(c, 422, 'VALIDATION_FAILED', 'Some fields are invalid.', { errors }),
      serverFault: false,
    };
  }
  if (err instanceof DomainError) {
    return {
      response: problem(c, err.status, err.code, err.message),
      serverFault: err.status >= 500,
    };
  }
  if (err instanceof HTTPException) {
    const status = err.status;
    return {
      response: problem(c, status, CODES[status] ?? 'INTERNAL', err.message || undefined),
      serverFault: status >= 500,
    };
  }
  // Never echo internal error messages to clients.
  return {
    response: problem(
      c,
      500,
      'INTERNAL',
      'Something went wrong. Quote the request id if you contact support.',
    ),
    serverFault: true,
  };
}
