import { getTableColumns, getTableName, sql } from 'drizzle-orm';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { withActor } from './context';
import * as schema from './schema/index';
import { connectAs, connectSuper, hasTestDb, migrateTestDb } from './test-db';

describe.skipIf(!hasTestDb)('database foundation (integration)', () => {
  const su = hasTestDb ? connectSuper() : (undefined as never);
  const api = hasTestDb ? connectAs('vandygo_api') : (undefined as never);

  beforeAll(async () => {
    await migrateTestDb();
  });

  afterAll(async () => {
    await api.close();
    await su.end();
  });

  it('migrations are idempotent', async () => {
    const second = await migrateTestDb();
    expect(second.applied).toEqual([]);
    expect(second.skipped.length).toBeGreaterThanOrEqual(3);
  });

  it('has the required extensions', async () => {
    const rows = await su<{ extname: string }[]>`select extname from pg_extension`;
    const names = rows.map((r) => r.extname);
    expect(names).toEqual(expect.arrayContaining(['postgis', 'btree_gist', 'citext', 'pgcrypto']));
  });

  it('seeds Pondicherry and its localities', async () => {
    const [city] = await su`select id, is_live from vg.cities where slug = 'pondicherry'`;
    expect(city?.is_live).toBe(true);
    const [{ count }] = (await su`
      select count(*)::int as count from vg.localities where city_id = ${city!.id}`) as unknown as [
      { count: number },
    ];
    expect(count).toBe(8);
  });

  it('btree_gist exclusion constraints reject overlapping periods (ADR-0004 assumption)', async () => {
    await su.begin(async (tx) => {
      await tx`create temp table occ (
        unit int, period tstzrange,
        exclude using gist (unit with =, period with &&)) on commit drop`;
      await tx`insert into occ values (1, tstzrange('2027-01-15 10:00+05:30', '2027-01-17 10:00+05:30', '[)'))`;
      // Back-to-back is fine with half-open ranges.
      await tx`insert into occ values (1, tstzrange('2027-01-17 10:00+05:30', '2027-01-18 10:00+05:30', '[)'))`;
      await tx`savepoint s`;
      const err =
        await tx`insert into occ values (1, tstzrange('2027-01-16 10:00+05:30', '2027-01-16 12:00+05:30', '[)'))`.catch(
          (e: { code?: string }) => e,
        );
      expect((err as { code?: string }).code).toBe('23P01');
      await tx`rollback to savepoint s`;
    });
  });

  describe('vandygo_api role', () => {
    it('can read the catalog but not write it', async () => {
      const rows = await api.db.select().from(schema.vehicleCategories);
      expect(rows.map((r) => r.slug)).toEqual(
        expect.arrayContaining(['scooter', 'ev_scooter', 'bike', 'car']),
      );
      await expect(
        api.db.insert(schema.vehicleBrands).values({ slug: 'x', name: 'X' }),
      ).rejects.toThrow(/permission denied/);
    });

    it('cannot run DDL in schema vg', async () => {
      await expect(api.db.execute(sql`create table vg.should_fail (id int)`)).rejects.toThrow(
        /permission denied/,
      );
    });

    it('has a statement timeout', async () => {
      const [row] = await api.client`show statement_timeout`;
      expect(row?.statement_timeout).toBe('5s');
    });
  });

  describe('withActor (RLS request context)', () => {
    const userId = '0190a5b0-0000-7000-8000-000000000001';
    const businessIds = [
      '0190a5b0-0000-7000-8000-0000000000b1',
      '0190a5b0-0000-7000-8000-0000000000b2',
    ];

    it('sets the context inside the transaction only', async () => {
      const inside = await withActor(
        api.db,
        { userId, audience: 'owner', businessIds },
        async (tx) => {
          const r = await tx.execute<{ uid: string; aud: string; bids: string[] }>(
            sql`select vg.app_user_id() as uid, vg.app_audience() as aud, vg.app_business_ids() as bids`,
          );
          return r[0];
        },
      );
      expect(inside).toEqual({ uid: userId, aud: 'owner', bids: businessIds });

      // Same pooled connection (max: 1): nothing leaks into the next transaction.
      const after = await api.db.execute<{ uid: string | null; bids: string[] }>(
        sql`select vg.app_user_id() as uid, vg.app_business_ids() as bids`,
      );
      expect(after[0]).toEqual({ uid: null, bids: [] });
    });

    it('rejects non-UUID identifiers before touching the database', async () => {
      await expect(
        withActor(api.db, { userId: "1' or '1'='1", audience: 'customer' }, async () => 1),
      ).rejects.toThrow(TypeError);
    });
  });

  it('Drizzle schema matches the database (drift check)', async () => {
    const tables = Object.values(schema).filter(
      (v): v is typeof schema.users =>
        typeof v === 'object' && v !== null && Symbol.for('drizzle:IsDrizzleTable') in v,
    );
    expect(tables.length).toBeGreaterThanOrEqual(7);
    for (const table of tables) {
      const name = getTableName(table);
      const dbCols = (
        await su<{ column_name: string }[]>`
          select column_name from information_schema.columns
           where table_schema = 'vg' and table_name = ${name}`
      ).map((r) => r.column_name);
      const drizzleCols = Object.values(getTableColumns(table)).map((c) => c.name);
      expect(drizzleCols.sort(), `columns of vg.${name}`).toEqual(dbCols.sort());
    }
  });
});
