# 04 — Database Design

The runnable DDL is [05-database-schema.sql](05-database-schema.sql). This document explains **why** the schema looks the way it does. It covers changes from the proposed entity list, per-table design notes, tenant isolation, indexing and data retention.

---

## 1. Design principles

1. **One database, one schema (`vg`), many tenants.** Each tenant-owned row carries `business_id`, even when it could be derived through a join. That makes Row-Level Security policies simple and fast, and every tenant query can use an index on `business_id`.
2. **The database enforces invariants that must never break.** These include overlapping reservations (exclusion constraint), one review per booking (unique), review eligibility (trigger), one active owner per business (partial unique), deposits never refunding more than was collected (check), and money never negative (checks).
3. **History is immutable.** Bookings snapshot their price and policy. Status changes are appended to `booking_status_history`. Audit logs are append-only, and the API role has no `UPDATE` or `DELETE` on them.
4. **Money is `bigint` paise.** Rates use basis points (`commission_bps = 800` means 8%).
5. **Time is `timestamptz`.** Periods are half-open `tstzrange '[)'`, so a booking ending at 10:00 and another starting at 10:00 do not overlap.

## 2. Changes from the proposed entity list

| Proposed | Final | Reason |
|---|---|---|
| `users` | `users` + `auth_sessions`, `auth_otp_challenges`, `auth_totp_factors`, `platform_admins` | Audience-scoped sessions; admins kept apart from normal users |
| `customer_profiles` + `customers` | `customer_profiles` (platform identity) + **`business_customers`** (business-side record, including walk-ins) | MR-03: owners need customers without platform accounts, plus private notes per business |
| `vehicle_pricing` | **`rate_plans`** + **`rate_plan_rules`** | One pricing template shared by many identical units. Weekend and seasonal rules are separate rows. |
| `vehicle_availability_blocks` | **`vehicle_occupancies`** | **One table for holds, bookings, maintenance and manual blocks**, so a single exclusion constraint covers every kind of conflict. Two tables cannot share an exclusion constraint. |
| `vehicle_inspections` + `vehicle_returns` | `vehicle_inspections` (`kind = pickup|return`) + `booking_charges` (post-rental lines) | Same shape for both. Return charges belong to the booking's charge ledger. |
| `subscriptions` | `commission_plans` + `business_commission_assignments` (+ `platform_invoices`) | One flexible model covers free, commission, subscription and hybrid |
| `deposits`, `refunds`, `payments` | Kept, with `received_by` and `held_by` columns | Makes explicit who actually holds the money (MR-09) |
| — | **Added** `cities`, `localities`, `vehicle_categories`, `vehicle_brands`, `vehicle_models` | Admin-managed catalog; consistent filters; multi-city expansion |
| — | **Added** `branch_hours`, `branch_closures`, `rental_policies` | Opening-hours validation, policy snapshots |
| — | **Added** `booking_charges`, `booking_extensions`, `gateway_events`, `idempotency_keys`, `content_reports`, `dispute_messages`, `notification_deliveries`, `platform_settings`, `platform_invoices`, `business_verification_reviews` | Operational needs found during design |

## 3. Entity relationship overview

The full ERD is in [diagrams/erd.md](diagrams/erd.md). This is the core:

```mermaid
erDiagram
  users ||--o| customer_profiles : has
  users ||--o{ business_members : "member of"
  businesses ||--o{ business_members : has
  businesses ||--o{ branches : operates
  businesses ||--o{ rate_plans : defines
  branches ||--o{ vehicles : houses
  vehicle_models ||--o{ vehicles : "is model of"
  rate_plans ||--o{ vehicles : prices
  vehicles ||--o{ vehicle_occupancies : "blocked by"
  bookings ||--o| vehicle_occupancies : "holds (live)"
  businesses ||--o{ business_customers : knows
  business_customers ||--o{ bookings : places
  bookings ||--o{ booking_charges : itemises
  bookings ||--o{ payments : receives
  bookings ||--o| deposits : secures
  bookings ||--o| reviews : "reviewed by"
  bookings ||--o| platform_commissions : accrues
```

## 4. Table-by-table design notes

Notation: **PK** primary key, **FK** foreign key, **UQ** unique, **IX** index, **T** tenant-scoped (has `business_id` + RLS).

### 4.1 Identity

| Table | PK | Key FKs | Unique / Index | Tenancy | Notes |
|---|---|---|---|---|---|
| `users` | `id` | — | UQ `phone_e164`, UQ `email` (citext) | Platform | One identity, whether the person is a customer, an owner or both. `password_hash` is null for OTP-only users. |
| `auth_sessions` | `id` | `user_id` | UQ `token_hash`; IX live sessions per user | Platform | `audience` locks the session to one app. Only the SHA-256 of the cookie token is stored. |
| `auth_otp_challenges` | `id` | — | IX `(phone, created_at desc)` | Platform | Supports rate limits (N per hour) and attempt counting. Purged after 7 days. |
| `auth_totp_factors` | `user_id` | `users` | — | Platform | TOTP secret envelope-encrypted with an app key. Mandatory for admins. |
| `platform_admins` | `user_id` | `users` | — | Platform | The **only** grant of admin power. Kept separate from business roles. |

### 4.2 Catalog

| Table | Notes |
|---|---|
| `cities` | `center` + `default_radius_m` drive the "near Pondicherry" search. `is_live` gates which cities customers can pick. |
| `localities` | Named areas (White Town, Auroville, Villianur…) with a centre point (GiST IX) and an optional polygon. Used for search entry points and the pickup-area label. |
| `vehicle_categories` | `min_driver_age` and `required_licence_classes` drive eligibility (R-11, MR-07). |
| `vehicle_brands`, `vehicle_models` | Owners **pick** a model instead of typing free text, which gives clean filters and comparison. Unknown models trigger an "add model" request to the admin. |

### 4.3 Business

| Table | PK | Unique / Index | T | Notes |
|---|---|---|---|---|
| `businesses` | `id` | UQ `slug`; IX `status` | root | Tenant root. Holds denormalised ranking signals (`rating_avg`, `response_rate_30d`…) refreshed by the worker. `pan_last4` only, never the full PAN. |
| `business_members` | `id` | UQ `(business_id, user_id)` active; UQ one active `owner`; IX `user_id` | ✓ | `branch_ids` restricts staff to branches (null = all). Invitations live here (`status = invited`). |
| `business_documents` | `id` | IX live docs per business | ✓ | Private bucket key + SHA-256 (tamper evidence, duplicate detection). Replacing a document sets `superseded_at` on the old row, which is never overwritten. |
| `business_verification_reviews` | `id` | — | admin | Every admin decision, with a checklist JSON. This is the history of verification. |
| `branches` | `id` | GiST `location`; IX `(city_id)` active | ✓ | `geography(Point)` gives distance in metres without projection maths. `turnaround_minutes` feeds the buffer (R-06). |
| `branch_hours`, `branch_closures` | composite / `id` | | ✓ | Weekday 0 = Sunday, evaluated in IST. |
| `rental_policies` | `id` | UQ one default per business | ✓ | Versioned. Bookings copy the whole policy into `policy_snapshot`. |

### 4.4 Fleet

| Table | Unique / Index | T | Notes |
|---|---|---|---|
| `rate_plans` | IX `business_id` | ✓ | Pricing template. Checks keep hourly price and min hours together, and require included km to come with an extra-km price. |
| `rate_plan_rules` | IX `rate_plan_id` | ✓ | `weekend` (weekdays array) or `season`/`specific_dates` (daterange). Highest `priority` wins per day. |
| `vehicles` | **UQ `registration_number` among non-archived, platform-wide**; partial IX for searchable vehicles | ✓ | One row per physical unit. The platform-wide unique registration number stops the same vehicle being listed by two businesses (fraud control). `is_listed = false` means walk-in only. |
| `vehicle_images` | IX by vehicle, IX by offer (branch, model) | ✓ | Images attach to a unit or to an offer (all Activas at a branch share a gallery). |
| `vehicle_documents` | IX `valid_until` | ✓ | Feeds expiry reminders and the R-03 bookability rule (via the denormalised `*_valid_until` columns on `vehicles`). |
| `maintenance_records` | IX `vehicle_id` | ✓ | A scheduled maintenance window inserts a `vehicle_occupancies` row of kind `maintenance`. |

### 4.5 Availability: `vehicle_occupancies`

This is the most important table in the system. See [12](12-booking-and-availability-engine.md) for the full engine.

```sql
CONSTRAINT occ_no_overlap EXCLUDE USING gist (
  vehicle_id WITH =,
  period     WITH &&
) WHERE (released_at IS NULL)
```

- `btree_gist` lets a GiST index combine equality on `uuid` with range overlap.
- **Unreleased rows** (holds, confirmed or active bookings, maintenance, manual blocks) can never overlap for the same vehicle. PostgreSQL enforces this under concurrent transactions: the second inserter waits for the first to commit, then fails with SQLSTATE `23P01`.
- A row **stops blocking** by setting `released_at` (cancel, reject, expire, complete-early). Rows are never deleted, which keeps a full history of the calendar.
- `hold_expires_at` marks a tentative hold. Because `now()` cannot appear in a constraint predicate, expiry is **materialised**: expired holds are released lazily inside booking transactions and swept by the worker every minute (§5 of doc 12).
- For bookings, `period = [pickup, return + turnaround)`. The customer-facing `bookings.rental_period` excludes the buffer.

### 4.6 Customers

| Table | T | Notes |
|---|---|---|
| `customer_profiles` | self | Masked licence number only (`TN01 ********1234`). Licence classes are declared by the customer and checked against the category. |
| `customer_documents` | self (RLS) | Private bucket, SSE-KMS. **Owners have no SELECT policy.** Access only through `owner_get_customer_document()`, which checks the booking window and writes an audit row. |
| `business_customers` | ✓ | The business's own CRM row. `user_id` is null for walk-ins. `notes` and `is_blocked` are private to the business and never visible to the customer or other businesses. |

### 4.7 Bookings

| Table | Key constraints | Notes |
|---|---|---|
| `bookings` | UQ `code`; checks on period validity, a marketplace booking requiring a customer, and a pending booking requiring `respond_by` | `vehicle_id` is the **allocated unit** and can be reassigned before pickup. `model_id` and `rate_plan_id` record what the customer booked. `pricing_snapshot` / `policy_snapshot` are immutable JSON (R-09). `version` supports optimistic locking on owner edits. |
| `booking_status_history` | IX `(booking_id, created_at)` | Append-only state transitions with actor and reason. |
| `booking_charges` | IX `booking_id` | Every line that makes up the price (rental days, delivery, discounts) plus post-rental lines (extra km, late, fuel, damage with photo evidence). `voided_at` instead of delete. |
| `booking_extensions` | | Requests to change the period. `conflict` status when the occupancy update fails with `23P01`. |
| `rental_agreements` | UQ `booking_id` | PDF in the private bucket plus content hash. Acceptance timestamp and IP. |
| `vehicle_inspections` | UQ `(booking_id, kind)` | At most one pickup and one return inspection per booking. |

### 4.8 Money

| Table | Notes |
|---|---|
| `payments` | Records money **in**. `received_by` is `business` (cash/UPI to the owner; the MVP case) or `platform_gateway` (P2). Unique gateway payment id gives idempotent webhooks. |
| `deposits` | One row per booking. Check: `deducted + refunded ≤ collected`. `held_by = business` in the MVP. |
| `refunds` | Records money **out**: deposit returns, cancellation refunds, and refunds of late payments after hold expiry. |
| `gateway_events` | Webhook inbox. UQ `(gateway, event_id)`; signature validity stored. Processing is idempotent and retryable. |
| `commission_plans`, `business_commission_assignments` | Assignment periods for one business cannot overlap (exclusion constraint on `daterange`). |
| `platform_commissions` | One ledger row per completed marketplace booking (UQ `booking_id`). Status runs accrued → invoiced → paid, or waived/reversed. |
| `platform_invoices` | Monthly statements to businesses (P2 automation; MVP can generate manually). |

### 4.9 Trust, comms and platform

| Table | Notes |
|---|---|
| `reviews` | UQ `booking_id` (one per booking). A trigger enforces eligibility (completed, own booking, within 30 days) even if the API has a bug. |
| `content_reports` | UQ `(target, reporter)` stops report spam. Open-queue index for the admin. |
| `disputes`, `dispute_messages` | Threaded. `is_internal` for admin-only notes. |
| `notifications`, `notification_deliveries` | In-app inbox plus per-channel delivery tracking. Destinations are stored masked. |
| `idempotency_keys` | PK `(user_id, key)`. Replays return the stored response. Purged after 48 h. |
| `audit_logs` | **Partitioned monthly** by `occurred_at`. Append-only: `UPDATE`/`DELETE` revoked from all application roles. |

## 5. Tenant isolation model

Three layers, each sufficient on its own for the common case:

1. **API guards.** Every owner route is `/v1/owner/businesses/{businessId}/…`. Middleware loads the caller's membership for that business and checks the permission (`bookings.accept`, etc.) before the handler runs. A missing membership returns `404` (not `403`), so the API does not reveal that the business exists.
2. **Repository scoping.** Every tenant repository function in `packages/core` takes `businessId` as a required first argument and adds `WHERE business_id = $1`. A lint rule bans raw queries outside the repository layer.
3. **PostgreSQL RLS.** The API connects as `vandygo_api` (`NOBYPASSRLS`). Each transaction sets `app.user_id` and `app.business_ids` with `set_config(…, true)`, which is transaction-local and so safe with pooling. If layers 1 and 2 are both bypassed by a bug, the database still returns no rows from other tenants.

Customer data uses the same layers with `app.user_id`. Customer-initiated commands that must write tenant rows run in a narrowly scoped `withBusinessScope()` ([07 §5.3](07-authentication-and-security.md#53-scoped-elevation-for-customer-commands)).

Admin routes use the `vandygo_admin` role (`BYPASSRLS`), reachable only from the admin-api host, with mandatory audit logging in the application layer.

## 6. Data retention schedule

Retention follows "keep only as long as needed for the purpose or required by law". These are **proposed defaults to confirm with a CA and legal counsel**, especially tax-record periods and any Motor Vehicles / police-verification record-keeping duties for rental operators.

| Data | Retention | Action at end |
|---|---|---|
| OTP challenges | 7 days | Hard delete |
| Sessions | 30 days after expiry/revocation | Hard delete |
| Idempotency keys | 48 hours | Hard delete |
| Customer KYC documents (images) | While the account is active + **90 days** after the last completed booking, or on account deletion (subject to open disputes) | Delete the object, null `storage_key`, keep the metadata row |
| Masked licence number, KYC status | Life of the account | Anonymise on deletion |
| Bookings, charges, payments, refunds, commissions, invoices | **8 years** (proposed, aligned with typical Indian tax-record practice; confirm with a CA) | Anonymise customer PII on account deletion, keep the financial record |
| Inspection photos | 1 year after booking completion (or until any dispute closes) | Delete objects |
| Business verification documents | Life of the business + 3 years | Delete objects |
| Reviews | Life of the business | Anonymise the author on account deletion ("Verified renter") |
| Audit logs | 3 years hot; older partitions exported to cold storage, then dropped | Partition drop |
| Notifications | 1 year | Hard delete |
| Gateway webhook payloads | 1 year (the financial facts live in `payments`) | Hard delete |

**Account deletion flow:** the customer requests deletion → blocked while there are active or confirmed bookings or open disputes → `users.status = deleted`, phone/email/name replaced with tombstones, KYC objects deleted, `business_customers` rows anonymised. Booking and financial rows are kept, but they no longer identify the person.

## 7. Indexing and performance notes

| Query | Supporting index |
|---|---|
| "Is this unit free for [a, b)?" | The exclusion constraint's GiST index on `(vehicle_id, period)`, partial on `released_at IS NULL` |
| Search candidates in a city | `vehicles_search_idx` (partial: active, listed, approved) + `branches_city_idx` |
| "Within 5 km of point" | GiST on `branches.location` (`ST_DWithin`) |
| Owner booking list by status/date | `bookings_business_status_idx (business_id, status, lower(rental_period))` |
| Expiry sweeps | `bookings_pending_deadline_idx`, `occ_expiring_holds_idx` (partial) |
| Overdue rentals | `bookings_active_due_idx` (partial on `status = 'active'`) |
| Customer "my bookings" | `bookings_customer_idx` |
| Public reviews | `reviews_business_idx` (partial on published) |

At pilot scale (thousands of vehicles) every query above is index-driven and well under 50 ms. Load testing in [17](17-testing-strategy.md) checks this at 10× pilot volume.

## 8. Migrations

- The schema is defined in Drizzle (`packages/database/schema/*.ts`) **and** SQL migrations. Anything Drizzle cannot express (exclusion constraints, RLS, functions, triggers, partitions) lives in hand-written `.sql` files in the same ordered migration sequence.
- Migrations run in CI against a disposable PostGIS container, and in deploys before the new API version starts.
- Rule: **expand → migrate → contract.** Columns are added nullable and backfilled, and old columns are removed in a later release, so deploys never need downtime.
