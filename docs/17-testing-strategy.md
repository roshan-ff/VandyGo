# 17 — Testing Strategy

## 1. Test pyramid

| Layer | Tool | Runs against | Scope | When |
|---|---|---|---|---|
| Unit | Vitest | Pure TypeScript | Pricing, state machine transition table, authz matrix, policy calculations, formatters | Every commit |
| Property-based | fast-check (in Vitest) | Pure TypeScript | Pricing invariants, occupancy model simulation | Every commit |
| Integration | Vitest + **Testcontainers** (`postgis/postgis:16`) | Real PostgreSQL with all migrations, RLS and constraints | Repositories, transactions, exclusion constraint, RLS, triggers, jobs | Every commit (CI) |
| API contract | Vitest + Hono test client | In-process API + real database | Every endpoint: validation, auth, tenant isolation, error codes | Every commit |
| End-to-end | Playwright | Staging (Vercel + Supabase staging project) | Critical user journeys in all three apps | PRs to `main` + nightly |
| Concurrency / load | Node workers + **k6** | Real API + database | Double booking, search latency | Nightly + before release |
| Manual / exploratory | Postman collection + checklists | Staging | Pilot readiness, accessibility, devices | Per milestone |

**Coverage targets:** `packages/core` ≥ 90% of lines, with 100% of transition-table and pricing branches. Coverage of UI code is not a target; E2E journeys are.

**Rule:** integration tests **never mock PostgreSQL.** The guarantees we rely on (exclusion constraints, RLS, triggers) exist only in the real database.

## 2. Test data

- `packages/database/seed/` provides fixtures: 3 businesses (A: approved, instant; B: approved, request mode; C: submitted/unapproved), 2 branches, 4 models, 12 units, 3 customers (one without KYC, one under 21), and admins for each role.
- Factories (`makeBusiness()`, `makeBooking({ status: 'confirmed' })`) for each test. Every integration test runs in its own transaction or schema and rolls back or drops afterwards.
- Time is controlled via an injectable `Clock` in core. Database `now()` is used for expiry checks, so expiry tests also use short real durations (seconds), or `SET LOCAL` plus a test-only `vg.now()` wrapper if necessary.

## 3. Test scenarios

IDs referenced from GitHub issues. **Bold** = release-blocking.

### 3.1 Multiple businesses and tenant isolation (T-ISO)

| ID | Scenario | Expected |
|---|---|---|
| **T-ISO-01** | For **every** owner route (auto-generated from the route table), an owner of business A calls it with business B's id | 404; no data; audit entry for a denied attempt |
| **T-ISO-02** | Owner A calls `GET /bookings/{id}` with a booking id that belongs to B, under A's businessId path | 404 |
| **T-ISO-03** | Bypass test: call a repository function with A's context but B's id, directly at the database layer as `vandygo_api` | RLS returns 0 rows; insert fails the WITH CHECK |
| **T-ISO-04** | Customer X fetches customer Y's booking / documents | 404 |
| **T-ISO-05** | Staff restricted to branch 1 lists bookings | Only branch 1 |
| T-ISO-06 | Customer session cookie used on an owner route; owner cookie on admin-api | 401 |
| T-ISO-07 | Owner A's `business_customers.notes` never appear in any customer- or B-facing response | Snapshot check of serializers |

### 3.2 Business verification and listing approval (T-VER)

| ID | Scenario | Expected |
|---|---|---|
| **T-VER-01** | An unapproved business with complete listings | Absent from search, profile 404, booking create → 404 |
| T-VER-02 | Submit with missing documents | 422 with `missing[]` list |
| T-VER-03 | Admin approves → listings searchable within cache TTL | Appears |
| T-VER-04 | Request changes → owner resubmits → status `submitted` | History has 2 reviews |
| **T-VER-05** | Suspend with "cancel" policy | Listings hidden; pending auto-rejected; future confirmed cancelled + notified |
| T-VER-06 | Vehicle with `moderation_status = pending` from an approved business | Not in search |
| T-VER-07 | Same registration number added by a second business | 409 `REGISTRATION_ALREADY_LISTED` |
| T-VER-08 | Vehicle with insurance expiring before the pickup date | Excluded from search for that period only |
| T-VER-09 | Submit with no rental permit uploaded (D2) | Submission accepted; admin can approve; `rental_permit_status = not_provided` |
| **T-API-PERMIT** | Every public and `/v1/me` response schema, plus rendered customer pages and JSON-LD | No `rentalPermit`, `registrationType` or permit text present; admin responses do include them |

### 3.3 Search and availability filtering (T-SRCH)

| ID | Scenario | Expected |
|---|---|---|
| **T-SRCH-01** | Unit booked 10:00–18:00; search 12:00–14:00 | Excluded |
| **T-SRCH-02** | Unit booked until 10:00 with a 60-min buffer; search from 10:30 | Excluded. From 11:00: included. |
| T-SRCH-03 | Adjacent ranges `[a,b)` and `[b,c)` with buffer 0 | Included (no overlap) |
| **T-SRCH-04** | Expired hold (`hold_expires_at` in the past, not yet released) | Unit counted as free |
| T-SRCH-05 | Offer with 3 units, 2 busy | `availableUnits = 1` |
| T-SRCH-06 | Maintenance block overlapping | Excluded |
| T-SRCH-07 | Each filter individually and combined (category, price, transmission, fuel, brand, rating, instant, delivery, distance) | Correct subsets |
| T-SRCH-08 | Sorts: price (by total for period), rating (Bayesian), distance | Correct order, stable pagination (no dupes or gaps across pages) |
| T-SRCH-09 | Period crossing a weekend with a weekend rule | Search total = quote total = booking total |
| T-SRCH-10 | Diversity rule | ≤ 3 offers per business in the top 10 (recommended sort) |
| T-SRCH-11 | Performance: 5k vehicles, 50k occupancies | p95 < 400 ms (k6) |

### 3.4 Booking conflicts and concurrency (T-CONC) ⭐

| ID | Scenario | Expected |
|---|---|---|
| **T-CONC-01** | **Critical test.** Two customers simultaneously book the **same single-unit offer** for overlapping periods. Run with 2, 10 and 50 parallel requests on separate connections, repeated 200 times. | **Exactly one** booking created per round; all others `409 VEHICLE_UNAVAILABLE`; the database invariant holds; no 500s |
| **T-CONC-02** | Offer with 3 units, 10 concurrent overlapping requests | Exactly 3 succeed, each on a different unit |
| **T-CONC-03** | Concurrent: owner accepts pending booking X while the sweeper expires X | Exactly one outcome (confirmed or expired); occupancy state consistent |
| **T-CONC-04** | Concurrent: owner creates a maintenance block vs a customer booking on the same unit and period | Exactly one succeeds |
| **T-CONC-05** | Concurrent: extension of booking A vs a new booking B starting at A's end | Exactly one succeeds |
| **T-CONC-06** | Concurrent reassign of two bookings onto the same free unit | Exactly one succeeds |
| T-CONC-07 | Same `Idempotency-Key` sent 5× concurrently | One booking; identical responses |
| T-CONC-08 | Customer cancels while owner accepts | One outcome; no live occupancy if cancelled |
| **T-CONC-09** | Model-based randomized test: 1,000 random operations (create/accept/reject/cancel/extend/block/reassign/expire) across 20 workers | Invariants 1–4 ([12 §7](12-booking-and-availability-engine.md#7-invariants-checked-by-tests)) hold after every run |

**T-CONC-01 implementation sketch:**

```ts
it('never confirms two overlapping bookings for one unit', async () => {
  const offer = await seed.singleUnitOffer({ mode: 'instant' });
  for (let round = 0; round < 200; round++) {
    const customers = await seed.customers(10);
    const period = randomOverlappingPeriods(10, { anchor: offer.freeWindow() });
    const results = await Promise.allSettled(
      customers.map((c, i) => api.as(c).post('/v1/me/bookings', {
        quoteId: await quote(offer, period[i]), acceptTerms: true,
      }, { idempotencyKey: randomUUID() })));
    const created = results.filter(r => r.status === 'fulfilled' && r.value.status === 201);
    expect(created).toHaveLength(1);                         // exactly one winner
    expect(results.every(r => r.status === 'fulfilled' && [201, 409].includes(r.value.status))).toBe(true);
    expect(await db.overlappingLiveOccupancies()).toEqual([]); // invariant
    await reset(offer);
  }
});
```

The API under test uses a real connection pool (size ≥ 10), so requests genuinely run in parallel in PostgreSQL.

### 3.5 Expiry (T-EXP)

| ID | Scenario | Expected |
|---|---|---|
| **T-EXP-01** | Pending request; `respond_by` passes; job runs | Status `expired`; occupancy released; customer notified once |
| **T-EXP-02** | Worker down; a new customer books the same unit after expiry | Lazy release lets the new booking succeed; the old one becomes `expired` |
| T-EXP-03 | Owner accepts 1 s after expiry | 409 `BOOKING_EXPIRED` |
| T-EXP-04 | `respond_by` computation: short-notice (< 6 h), cap at pickup − 30 min, disallow when < 5 min | Correct values |
| T-EXP-05 | Sweeper idempotency: run twice concurrently | No duplicate history or notifications |
| T-EXP-06 | Pending cap: 4th concurrent pending request by one customer | 429 `PENDING_LIMIT_REACHED` |

### 3.6 Cancellation (T-CANCEL)

| ID | Scenario | Expected |
|---|---|---|
| **T-CANCEL-01** | Customer cancels > 24 h before pickup on tiers {24h:100%, 0h:50%} | Refund preview 100%; occupancy released |
| T-CANCEL-02 | Cancels 3 h before | 50%; a `cancellation_fee` charge line |
| **T-CANCEL-03** | Owner changes the policy after booking | The booking uses its snapshot |
| T-CANCEL-04 | Owner cancels a confirmed booking | Reason required; customer full refund (P2); owner cancellation rate updated |
| T-CANCEL-05 | Cancel an `active` booking | 409 `INVALID_TRANSITION` |
| T-CANCEL-06 | Admin cancel | Reason required; audit row |

### 3.7 Payments and refunds (T-PAY)

| ID | Scenario | Expected |
|---|---|---|
| T-PAY-01 | Record deposit ₹1,000 at pickup; deduct ₹300 damage; refund ₹700 | Deposit status `refunded`; check constraint satisfied |
| **T-PAY-02** | Attempt refund > collected − deducted | Rejected (application + database check) |
| T-PAY-03 | Partial payments → balance due | Correct balance |
| (P2) **T-PAY-10** | Webhook with an invalid signature | 401; nothing stored as valid |
| (P2) **T-PAY-11** | The same webhook delivered 3× | One payment row |
| (P2) T-PAY-12 | Webhook amount ≠ order amount (tampered payload, valid fetch) | The fetched amount is trusted; mismatch flagged |
| (P2) **T-PAY-13** | Payment captured after hold expiry, unit taken | Automatic refund created; customer notified |
| (P2) T-PAY-14 | Payment captured after expiry, unit still free | Re-acquired; confirmed |

### 3.8 KYC permissions (T-KYC)

| ID | Scenario | Expected |
|---|---|---|
| **T-KYC-01** | Owner with a pending booking requests the customer's DL URL | 200; 5-min signed URL; audit row `kyc.document.view` |
| **T-KYC-02** | Owner with no booking with this customer | 404/403; no URL |
| **T-KYC-03** | Owner 31 days after completion | Denied |
| T-KYC-04 | `mechanic` role | Denied (permission) |
| T-KYC-05 | Signed URL used after 5 min | Supabase Storage denies |
| T-KYC-06 | Direct database `SELECT` on `customer_documents` as `vandygo_api` with owner context | 0 rows (RLS) |
| T-KYC-07 | Customer views their access log | Shows the owner view from T-KYC-01 |
| T-KYC-08 | Uploaded file is a renamed `.exe` / oversize | Rejected after magic-byte check / presign size limit |

### 3.9 Reviews (T-REV)

| ID | Scenario | Expected |
|---|---|---|
| **T-REV-01** | Review on a `confirmed` (not completed) booking | 422 (API) and trigger exception (direct DB) |
| **T-REV-02** | Second review for the same booking | 409 (unique) |
| T-REV-03 | Review another customer's booking | Rejected |
| T-REV-04 | 31 days after completion | Rejected |
| T-REV-05 | Report review → admin hides it | Removed from public list; rating aggregate recomputed |

### 3.10 Commission (T-COM)

| ID | Scenario | Expected |
|---|---|---|
| **T-COM-01** | 8% plan, base ₹2,000 | Commission ₹160 |
| T-COM-02 | Cap ₹300, base ₹6,000 at 8% | ₹300 |
| T-COM-03 | Walk-in booking completed | No ledger row |
| T-COM-04 | Damage and fuel charges excluded from base | Correct base |
| T-COM-05 | Plan assignment change mid-month | Booking uses the plan effective at `completed_at` |
| T-COM-06 | Overlapping plan assignments | Rejected by the exclusion constraint |
| T-COM-07 | Completed booking later refunded via dispute | Ledger row `reversed` |

### 3.11 Pricing (T-PRICE), property-based

- The total is never negative. Adding time never reduces the total (monotonic), except where the weekly alternative applies, in which case the total is ≤ the daily path.
- `hourly path ≤ daily price` for the same day.
- The sum of line items = total. All amounts are whole rupees.
- Weekend rule applied on the correct **IST** dates (a 23:30 IST Friday pickup → day boundaries in IST, not UTC).
- 60-min grace: a 24 h 59 min rental = 1 day; 25 h 01 min = 2 days.

## 4. End-to-end journeys (Playwright)

1. Customer: search → compare → offer → OTP login → request booking → (owner accepts in a second browser context) → customer sees confirmed.
2. Customer: instant booking → cancel → refund preview.
3. Owner: onboarding → submit → (admin approves) → listing visible in a customer search.
4. Owner: walk-in booking → pickup → return with damage → settlement → completed.
5. Customer: review after completion; owner reply.
6. Admin: suspend business → customer search no longer shows it.

Run on Chromium (desktop + Pixel 7 emulation) and WebKit (iPhone emulation).

## 5. Postman collection

[postman/vandygo.postman_collection.json](postman/vandygo.postman_collection.json) contains folders for Auth, Public, Customer, Owner, Admin and Concurrency. Collection variables: `baseUrl`, `adminBaseUrl`, `businessId`, `offerId`, `quoteId`, `bookingId`. Tests in each request assert status codes and save ids for the next request. The **Concurrency** folder is designed to be run with the Collection Runner or `newman run … --iteration-count 20` in parallel shells. It is a convenience for manual checks; the authoritative concurrency test is T-CONC in CI.

## 6. Release gates

A release to production requires: all **bold** tests green, T-CONC-01/02/09 green in the nightly run within the last 24 h, zero Sentry errors of severity ≥ error on staging for the release candidate for 24 h, and the migration dry-run on a production snapshot clone succeeding.
