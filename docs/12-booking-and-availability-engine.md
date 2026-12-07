# 12 — Booking & Availability Engine

The engine guarantees the marketplace's core promise: **a vehicle is never confirmed to two customers for overlapping time.** This document defines the booking state machine, the availability model, and the exact transaction strategy for every operation.

---

## 1. Core model

```
Offer (what customers see)        = branch × vehicle model × rate plan
  └─ Units (vehicles rows)        = physical vehicles; 1..n per offer
        └─ Occupancies             = time ranges a unit is unavailable
             kinds: booking (hold or firm) | maintenance | manual_block
```

- Customers book an **offer**. The engine allocates a **unit** atomically (MR-02).
- **Availability is derived from one table**, `vehicle_occupancies`. Nothing else decides whether a unit is free. Not `vehicles.status`, not a cached counter, not the frontend.
- **Unit-level invariant**, enforced by PostgreSQL: for any `vehicle_id`, unreleased occupancy periods never overlap.

```sql
EXCLUDE USING gist (vehicle_id WITH =, period WITH &&) WHERE (released_at IS NULL)
```

### Why an exclusion constraint, and not locks or "check then insert"

| Approach | Problem |
|---|---|
| `SELECT … WHERE NOT EXISTS overlap` then `INSERT` | A race: two transactions both see "free" and both insert. |
| `SELECT … FOR UPDATE` on the vehicle row | Works, but every code path must remember to lock, and maintenance blocks or admin scripts that skip it break the invariant. It also serialises all writes on a popular vehicle. |
| `SERIALIZABLE` isolation | Works, but retries are needed everywhere, and it is easy to misuse. |
| Application or Redis lock | Breaks when the lock expires mid-transaction. Extra infrastructure. |
| **Exclusion constraint** | **Declarative, always enforced, concurrency-safe, covers every writer** (API, worker, admin, psql). |

How it behaves under concurrency: when transaction T2 inserts a row that conflicts with an **uncommitted** row from T1, T2 **waits** for T1. If T1 commits, T2 fails with `23P01 exclusion_violation`. If T1 rolls back, T2 succeeds. The default `READ COMMITTED` isolation is sufficient.

## 2. Booking state machine

```mermaid
stateDiagram-v2
  [*] --> pending_owner: request mode
  [*] --> awaiting_payment: instant + advance required (P2)
  [*] --> confirmed: instant, no advance
  pending_owner --> confirmed: owner accepts (no advance)
  pending_owner --> awaiting_payment: owner accepts + advance (P2)
  pending_owner --> rejected: owner rejects
  pending_owner --> expired: respond_by passed
  pending_owner --> cancelled: customer cancels
  awaiting_payment --> confirmed: payment captured
  awaiting_payment --> expired: payment_due_by passed
  awaiting_payment --> cancelled: customer cancels
  confirmed --> active: pickup recorded
  confirmed --> cancelled: customer/owner/admin cancels
  confirmed --> no_show: customer did not arrive (grace passed)
  active --> completed: return recorded & settled
  completed --> [*]
  rejected --> [*]
  expired --> [*]
  cancelled --> [*]
  no_show --> [*]
```

| Status | Occupancy state | Blocks inventory? | Customer sees |
|---|---|---|---|
| `pending_owner` | live, `hold_expires_at = respond_by` | Yes, until the deadline | "Waiting for shop to confirm, by 14:30" |
| `awaiting_payment` (P2) | live, `hold_expires_at = payment_due_by` | Yes, until the deadline | "Pay ₹500 advance within 15 min to confirm" |
| `confirmed` | live, `hold_expires_at = NULL` | Yes | "Confirmed ✅" + pickup details |
| `active` | live | Yes (extended automatically if overdue) | "On rent, return by …" |
| `completed` | live, shrunk to actual return + buffer | Only until the buffer ends | "Completed: rate your rental" |
| `cancelled` / `rejected` / `expired` / `no_show` | released | No | Final status with reason |

**Transition rule:** every transition is a single function in `packages/core/booking/transitions.ts` that:
1. loads the booking `FOR UPDATE`;
2. asserts the current status is a valid source (a table-driven transition map);
3. changes the booking **and** its occupancy in the same transaction;
4. appends `booking_status_history` and `audit_logs`;
5. enqueues notifications into `vg.jobs` **inside the same transaction**, so a notification is sent if and only if the change committed.

## 3. Transaction recipes

The snippets are simplified SQL for the logic. The real code uses Drizzle inside `db.transaction()`.

### 3.1 Create booking (instant or request)

```sql
BEGIN;  -- READ COMMITTED
SELECT set_config('app.user_id', :customer_id, true);
-- core.withBusinessScope(:business_id) after verifying business approved:
SELECT set_config('app.business_ids', :business_id, true);

-- 0. Guard rails (fail fast with clear errors)
--    quote signature valid & unexpired; price re-computed == quote (else PRICE_CHANGED)
--    customer pending-request count < 3 (R-13); age & licence class OK; pickup within branch hours

-- 1. Candidate units for the offer, least-recently-returned first (spreads wear)
SELECT id FROM vehicles
 WHERE branch_id = :branch AND model_id = :model AND rate_plan_id = :plan
   AND status = 'active' AND is_listed AND moderation_status = 'approved' AND archived_at IS NULL
   AND insurance_valid_until >= :pickup_date AND registration_valid_until >= :pickup_date
 ORDER BY id;  -- (ordering heuristic in app)

-- 2. Lazily release expired holds on these units so stale holds never cause false conflicts
SELECT vg.release_expired_holds(:candidate_ids);

-- 3. Try each unit under a savepoint
SAVEPOINT try_unit;
INSERT INTO vehicle_occupancies (business_id, vehicle_id, kind, booking_id, period, hold_expires_at)
VALUES (:business_id, :unit_id, 'booking', :booking_id,
        tstzrange(:pickup, :return + make_interval(mins => :turnaround), '[)'),
        CASE WHEN :mode = 'request' THEN :respond_by END);
-- on 23P01 → ROLLBACK TO SAVEPOINT try_unit; next unit
-- if all units fail → ROLLBACK; return 409 VEHICLE_UNAVAILABLE (+ alternative offers)

-- 4. Insert booking (deferred FK: booking row first, or insert booking before occupancy — see note)
INSERT INTO bookings (...status = CASE :mode WHEN 'instant' THEN 'confirmed' ELSE 'pending_owner' END...);
INSERT INTO booking_charges ...;  INSERT INTO deposits ...;
INSERT INTO booking_status_history ...;
-- upsert business_customers for this customer
SELECT pgboss.send('booking.created', ...);           -- notification
SELECT pgboss.send('booking.expire', ..., startAfter => :respond_by);  -- request mode
COMMIT;
```

*Ordering note:* the occupancy references `bookings(id)`, so the booking row is inserted **first** (status set as above), and step 3 runs afterwards under savepoints with the booking's `vehicle_id` updated to the unit that succeeded. Everything is in one transaction, so nothing is visible until commit.

**Idempotency:** the request carries `Idempotency-Key`. A retried request with the same key returns the original response and never creates a second booking.

**Response deadline (`respond_by`):**
```
sla = business.owner_response_sla_minutes          (15–120, default 60)
if pickup - now < 6h: sla = 15 minutes
respond_by = min(now + sla, pickup - 30 minutes)
if respond_by <= now + 5 min → request mode not allowed; show only instant-bookable offers
```

### 3.2 Owner accepts a request

```sql
BEGIN;
SELECT * FROM bookings WHERE id = :id AND business_id = :biz FOR UPDATE;
-- assert status = 'pending_owner'
-- Is our hold still live?
SELECT id, hold_expires_at FROM vehicle_occupancies
 WHERE booking_id = :id AND released_at IS NULL FOR UPDATE;
-- Case A: live and not yet past hold_expires_at → firm it up
UPDATE vehicle_occupancies SET hold_expires_at = NULL WHERE id = :occ_id;
UPDATE bookings SET status = 'confirmed', respond_by = NULL, version = version + 1 WHERE id = :id;
-- Case B: hold already expired (race with sweeper) → booking is 'expired'; return 409 BOOKING_EXPIRED
COMMIT;
```

The `FOR UPDATE` on the booking row serialises "owner accepts" against "sweeper expires" and "customer cancels". Whichever commits first wins, and the others see the new status and fail cleanly.

**Owner cannot accept two overlapping bookings:** two requests for overlapping periods can never both hold the *same* unit, because the second request was allocated a different unit or rejected at creation. Acceptance never creates new occupancy, so it cannot create a conflict.

### 3.3 Owner rejects / customer cancels / owner cancels

```sql
BEGIN;
SELECT … FROM bookings WHERE id = :id FOR UPDATE;      -- assert valid source status
UPDATE vehicle_occupancies SET released_at = now(), release_reason = :reason
 WHERE booking_id = :id AND released_at IS NULL;
UPDATE bookings SET status = :new_status, cancelled_by = :actor, cancelled_at = now(), cancellation_reason = :r ...;
-- cancellation: compute refund/fee from policy_snapshot.cancellation_tiers → booking_charges + refunds
COMMIT;
```

Owner-initiated cancellation of a `confirmed` booking needs a reason and counts toward `owner_cancellation_rate_90d`, which feeds ranking.

### 3.4 Booking expiry (pending_owner / awaiting_payment)

Expiry uses **three mechanisms**, so inventory is never stuck and never released early:

1. **Lazy release:** every booking creation calls `release_expired_holds(candidate_units)` first, so an expired hold never blocks a new customer, even if the job runner is down.
2. **Scheduled job:** at creation, `booking.expire` is enqueued with `startAfter = respond_by`. The job transitions the booking to `expired` and releases its occupancy, if it is still pending.
3. **Sweeper (every minute, Supabase `pg_cron`):** `SELECT vg.release_expired_holds(NULL)` catches anything missed, independently of Vercel.

All three are idempotent. Search treats a hold whose `hold_expires_at <= now()` as free even before release ([08](08-marketplace-search-and-ranking.md)).

### 3.5 Late payment after hold expiry (P2)

The gateway webhook `payment.captured` arrives for a booking already `expired`:

1. In one transaction, try to re-insert the occupancy for the same unit, then any unit of the offer.
2. Success: set `confirmed` and notify ("Payment received, booking confirmed").
3. Failure: create a `refunds` row (`reason = late_payment_after_expiry`) and call the gateway refund API (idempotency key = payment id). Notify the customer.

### 3.6 Booking extension

```sql
BEGIN;
SELECT … FROM bookings WHERE id = :id FOR UPDATE;   -- status IN ('confirmed','active')
UPDATE vehicle_occupancies
   SET period = tstzrange(lower(period), :new_return + :turnaround, '[)')
 WHERE booking_id = :id AND released_at IS NULL;
-- 23P01 → the same unit is booked after us → extension impossible on this unit.
--   Option offered to owner: reassign the *next* booking to another unit (3.8), then retry.
UPDATE bookings SET rental_period = tstzrange(lower(rental_period), :new_return, '[)'), version = version + 1 ...;
INSERT INTO booking_charges (kind='rental', description='Extension 1 day', ...);
INSERT INTO booking_extensions (... status='approved');
COMMIT;
```

Customer-initiated extensions are requests (P2) and need owner approval. Owner-initiated extensions apply directly.

### 3.7 Maintenance block / manual block

```sql
BEGIN;
INSERT INTO maintenance_records (...) RETURNING id;
INSERT INTO vehicle_occupancies (kind='maintenance', vehicle_id, period, maintenance_id ...);
-- 23P01 → return 409 BLOCK_CONFLICTS_WITH_BOOKINGS with the list of conflicting bookings
--         (query: live occupancies overlapping the requested period on that unit)
COMMIT;
```

The owner then chooses to **reassign** the conflicting bookings to other units (§3.8) or shorten the block. A block can be ended early by setting `released_at` or by shrinking `period`.

### 3.8 Reassign a booking to another unit (owner)

```sql
BEGIN;
SELECT … FROM bookings WHERE id = :id FOR UPDATE;   -- status IN ('pending_owner','confirmed')
UPDATE vehicle_occupancies SET vehicle_id = :new_unit WHERE booking_id = :id AND released_at IS NULL;
-- 23P01 → new unit busy
UPDATE bookings SET vehicle_id = :new_unit ...;
COMMIT;
```

The new unit must belong to the same business. If it is a different model, the customer is notified, and only an upgrade or same-category model is allowed without customer consent.

### 3.9 Pickup → active

Precondition: status `confirmed`, now ≥ pickup − 2 h (configurable). The owner records the pickup inspection (odometer, fuel, photos, identity checked) and the deposit collected. One transaction: inspection insert, deposit `held`, payments rows, status `active`, `actual_pickup_at`.

### 3.10 Return → completed (Workflow D)

One transaction:
1. Insert the return inspection.
2. Compute post-rental charges via `pricing.settle()` (extra km, late, fuel, damage) and insert them as `booking_charges` with `is_post_rental = true`.
3. Record the payments collected and the deposit deduction and refund (`deposits`, `refunds`).
4. **Shrink the occupancy** to `[lower, actual_return + turnaround)`. If the return is early, inventory frees immediately.
5. Status `completed`, `completed_at = now()`.
6. Marketplace channel: insert `platform_commissions` (accrued).
7. Enqueue the settlement notification and the review invitation.

### 3.11 Overdue rentals (MR-05)

A scheduled job (Vercel Cron → `jobs`) runs every 10 minutes:
1. Find `active` bookings past `upper(rental_period) + late_grace`.
2. Try to extend the occupancy by 2 h at a time. If that succeeds, nothing more is needed (the late fee accrues at return).
3. If it fails with `23P01`, the next booking on this unit is now at risk. Alert the owner: "Activa KA-01 is overdue. Booking VG-8J2 at 16:00 needs another vehicle." The owner reassigns (§3.8) or contacts the customer.
4. Notify the late customer.

### 3.12 No-show

If a `confirmed` booking has no pickup by pickup + `no_show_grace` (default 2 h), the owner can mark `no_show`. The occupancy is released and the cancellation policy's no-show terms apply. Owners cannot mark no-show before the grace period. A no-show by the owner (customer arrives, no vehicle) is reported by the customer as a dispute and weighs heavily in reliability.

## 4. Pricing engine (`packages/core/pricing`)

Pure functions with no database access. The same code runs for search (exact price for the visible page), quote, booking and settlement.

```ts
quote(input: {
  ratePlan, rules[], period: {start, end}, tz: 'Asia/Kolkata',
  delivery?: {fee}, policy
}) → {
  lines: ChargeLine[],     // rental days, hourly, weekly, delivery, discounts
  rentalTotalPaise, depositPaise, grandTotalPaise,
  includedKm, extraKmPaise, lateFeePerHourPaise, fuelPolicy,
  cancellation: Tier[], explanation: string[]
}
```

**Algorithm:**
1. `minutes = end − start`. Reject if below the plan minimum (`min_hours`, else 24 h).
2. **Hourly path:** if the plan has an hourly price and the duration is at most 8 h, the price is `ceil(hours) × hourly`, **capped at the daily price for that day**.
3. **Daily path:** `days = ceil((minutes − grace) / 1440)` with grace = 60 min (returning 10:30 for a 10:00 pickup does not cost an extra day). Each day's price is the highest-priority matching rule for that day's **IST calendar date** (specific_dates > season > weekend > base).
4. **Weekly/monthly alternative:** if `days ≥ 7` and a weekly price exists, `alt = floor(days/7) × weekly + remainder-day prices`, and likewise for monthly at 30 days or more. Charge `min(daily path, alternative)`, so the customer always gets the better price, and the explanation line says so.
5. Add the delivery fee, if requested.
6. Round each line to the whole rupee (round half up). Totals are the sum of the rounded lines, so the customer-visible arithmetic always adds up.
7. The deposit is a separate figure, never included in `grandTotal`.

**Settlement** (`pricing.settle`): `extraKm = max(0, driven − includedKmPerDay × days)` × rate; `late = ceil((actualReturn − end − grace)/60min)` × hourly late fee, capped at one day's price; plus fuel and damage lines from the owner.

**Quote signing:** `POST /quotes` returns `quoteId` + `expiresAt` (10 min). The quote's canonical JSON is HMAC-signed. On booking, the server **recomputes** the price. If it differs (the owner changed prices), it returns `409 PRICE_CHANGED` with the new quote and never silently charges a different amount.

## 5. Hold expiry and inventory release (summary)

| Situation | Hold length | Released by |
|---|---|---|
| Request booking | `respond_by` (15–120 min) | Owner reject, customer cancel, expiry job, sweeper, lazy release |
| Awaiting payment (P2) | 15 min | Payment success (firmed), expiry |
| Checkout browsing (no submit yet) | **No hold** | n/a. Inventory is not reserved for browsing, which prevents hoarding. |

Trade-off (ADR-0011): holding inventory during owner review can briefly hide a vehicle from other customers. Short SLAs, the 3-pending cap and response-rate ranking keep this small. The alternative, non-blocking requests, would let owners accept overlapping requests and break the core promise.

## 6. Error codes

| Code | HTTP | When |
|---|---|---|
| `VEHICLE_UNAVAILABLE` | 409 | No unit free for the period (includes `alternatives[]`) |
| `PRICE_CHANGED` | 409 | Recomputed price differs from the quote (includes `newQuote`) |
| `QUOTE_EXPIRED` | 410 | Quote older than 10 min |
| `BOOKING_EXPIRED` | 409 | Owner acted after the hold expired |
| `INVALID_TRANSITION` | 409 | e.g. accepting a cancelled booking |
| `BLOCK_CONFLICTS_WITH_BOOKINGS` | 409 | Maintenance block overlaps bookings (includes `bookings[]`) |
| `EXTENSION_CONFLICT` | 409 | The unit is booked after this booking |
| `PENDING_LIMIT_REACHED` | 429 | Customer already has 3 pending requests |
| `OUTSIDE_BRANCH_HOURS` | 422 | Pickup or return outside opening hours |
| `DRIVER_NOT_ELIGIBLE` | 422 | Age or licence class mismatch |

## 7. Invariants checked by tests

1. Unreleased occupancies never overlap per vehicle (DB constraint plus a property test).
2. Every booking in `pending_owner|awaiting_payment|confirmed|active` has exactly one live occupancy.
3. Every booking in a terminal state except `completed` has no live occupancy.
4. `hold_expires_at IS NOT NULL` ⇔ the booking is `pending_owner|awaiting_payment`.
5. The sum of non-voided `booking_charges` equals `grand_total_paise` (pre-rental lines).
6. `deposits.deducted + refunded ≤ collected`.

A nightly job (`integrity.check`) runs invariants 2–5 as SQL and alerts on violations.
