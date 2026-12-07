import { z } from 'zod';
import { Problem } from './problem';
import type { RouteContract } from './route';

const json = (schema: z.ZodType) =>
  z.toJSONSchema(schema, { target: 'openapi-3.0', unrepresentable: 'any' }) as Record<
    string,
    unknown
  >;

function parameters(route: RouteContract) {
  const out: Record<string, unknown>[] = [];
  for (const [where, schema] of [
    ['path', route.params],
    ['query', route.query],
  ] as const) {
    if (!schema || !(schema instanceof z.ZodObject)) continue;
    for (const [name, prop] of Object.entries(schema.shape as Record<string, z.ZodType>)) {
      out.push({
        name,
        in: where,
        required: where === 'path' || !prop.safeParse(undefined).success,
        schema: json(prop),
      });
    }
  }
  return out;
}

/** Builds an OpenAPI 3.1 document from route contracts (VG-006). */
export function generateOpenApi(
  routes: readonly RouteContract[],
  info: { title: string; version: string; serverUrl: string },
) {
  const paths: Record<string, Record<string, unknown>> = {};
  for (const route of routes) {
    const op: Record<string, unknown> = {
      operationId: route.id,
      summary: route.summary,
      tags: route.tags,
      parameters: parameters(route),
      responses: {
        [String(route.successStatus ?? 200)]: {
          description: 'Success',
          content: { 'application/json': { schema: json(route.response) } },
        },
        default: {
          description: 'Error (RFC 9457 problem details)',
          content: {
            'application/problem+json': { schema: { $ref: '#/components/schemas/Problem' } },
          },
        },
      },
    };
    if (route.body) {
      op.requestBody = {
        required: true,
        content: { 'application/json': { schema: json(route.body) } },
      };
    }
    (paths[route.path] ??= {})[route.method.toLowerCase()] = op;
  }
  return {
    openapi: '3.1.0',
    info: { title: info.title, version: info.version },
    servers: [{ url: info.serverUrl }],
    paths,
    components: { schemas: { Problem: json(Problem) } },
  };
}
