import { customType } from 'drizzle-orm/pg-core';

/** citext (case-insensitive text) from the extensions schema. */
export const citext = customType<{ data: string }>({
  dataType: () => 'citext',
});

/**
 * PostGIS geography point. Read as WKB hex by default; queries that need coordinates
 * select ST_X/ST_Y (or ST_AsGeoJSON) explicitly. Writes use ST_GeogFromText via sql``.
 */
export const geographyPoint = customType<{ data: string }>({
  dataType: () => 'geography(Point,4326)',
});

export const geographyMultiPolygon = customType<{ data: string }>({
  dataType: () => 'geography(MultiPolygon,4326)',
});
