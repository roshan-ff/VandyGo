import { sql } from 'drizzle-orm';
import type { Database, Transaction } from './client';

export type Audience = 'customer' | 'owner' | 'admin' | 'system';

export interface ActorContext {
  userId: string | null;
  audience: Audience;
  /** Businesses the actor is an active member of; drives RLS tenant isolation. */
  businessIds?: readonly string[];
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/**
 * Runs `fn` in a transaction whose RLS context is the given actor (docs/04 §tenant isolation).
 * The settings are transaction-local (`set_config(..., true)`), so they can never leak to the
 * next request that reuses the pooled connection.
 */
export async function withActor<T>(
  db: Database,
  actor: ActorContext,
  fn: (tx: Transaction) => Promise<T>,
): Promise<T> {
  if (actor.userId !== null && !UUID.test(actor.userId)) {
    throw new TypeError('withActor: userId must be a UUID or null');
  }
  const businessIds = actor.businessIds ?? [];
  for (const id of businessIds) {
    if (!UUID.test(id)) throw new TypeError('withActor: businessIds must be UUIDs');
  }
  return db.transaction(async (tx) => {
    await tx.execute(sql`
      select set_config('app.user_id', ${actor.userId ?? ''}, true),
             set_config('app.audience', ${actor.audience}, true),
             set_config('app.business_ids', ${businessIds.join(',')}, true)`);
    return fn(tx);
  });
}
