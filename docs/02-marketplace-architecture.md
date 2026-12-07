# 02 — Marketplace Architecture

This document describes the marketplace as a system: who participates, which data each party may see, and how the four critical workflows (A–D) run end to end. Code-level structure is in [03](03-application-architecture.md). The booking concurrency mechanics are in [12](12-booking-and-availability-engine.md).

---

## 1. Context diagram

```mermaid
flowchart TB
  subgraph Customers
    G[Guest] --> CA
    CU[Customer] --> CA
  end
  subgraph Businesses
    OW[Owner] --> OA
    ST[Staff] --> OA
  end
  subgraph Platform
    AD[Admin] --> AA
  end

  CA[Customer app<br/>vandygo.com] -->|HTTPS JSON| API
  OA[Owner app<br/>owners.vandygo.com] -->|HTTPS JSON| API
  AA[Admin app<br/>admin.vandygo.com] -->|HTTPS JSON| AAPI

  subgraph Backend [Single backend codebase]
    API[api.vandygo.com<br/>public + customer + owner routes]
    AAPI[admin-api.vandygo.com<br/>admin routes only]
    WK[Jobs<br/>Vercel Cron + vg.jobs]
  end

  API --> DB[(PostgreSQL)]
  AAPI --> DB
  WK --> DB
  API --> OBJ[(Object storage<br/>public + private buckets)]
  AAPI --> OBJ
  WK --> SMS[SMS · MSG91]
  WK --> EM[Email · SES]
  WK --> WA[WhatsApp Cloud API · P2]
  PGW[Payment gateway · P2] -->|signed webhook| API
```

The API and the admin API are **the same code and container image**, started with a different `ROUTES=public|admin` flag on separate hostnames. Admin routes are never mounted on the public host, so a bug in public routing cannot expose them.

## 2. Domain map (bounded contexts inside the monolith)

| Context | Owns | Key tables |
|---|---|---|
| **Identity** | Users, sessions, OTP, admin accounts | `users`, `auth_*`, `platform_admins` |
| **Catalog** | Reference data | `cities`, `localities`, `vehicle_categories`, `vehicle_brands`, `vehicle_models` |
| **Business** | Businesses, members, branches, verification | `businesses`, `business_members`, `branches`, `business_documents`, `business_verification_reviews` |
| **Fleet** | Vehicles, pricing, documents, maintenance | `vehicles`, `rate_plans`, `rate_plan_rules`, `vehicle_documents`, `maintenance_records` |
| **Availability** | The single source of truth for "is this vehicle free?" | `vehicle_occupancies` |
| **Booking** | Quotes, bookings, lifecycle, inspections | `bookings`, `booking_charges`, `booking_status_history`, `vehicle_inspections` |
| **Customer** | Profiles, KYC, business–customer relationship | `customer_profiles`, `customer_documents`, `business_customers` |
| **Money** | Payments, deposits, refunds, commission | `payments`, `deposits`, `refunds`, `platform_commissions`, `commission_plans` |
| **Trust** | Reviews, reports, disputes | `reviews`, `content_reports`, `disputes` |
| **Comms** | Notifications | `notifications`, `notification_deliveries` |
| **Platform** | Settings, audit | `platform_settings`, `audit_logs` |

**Rule:** a context changes only its own tables. Cross-context work goes through the other context's service functions in `packages/core`. For example, Booking calls `availability.reserve()` and never inserts into `vehicle_occupancies` itself.

## 3. Data visibility matrix

| Data | Guest | Customer (self) | Owner/staff (own business) | Other business | Admin |
|---|---|---|---|---|---|
| Approved business public profile | ✅ | ✅ | ✅ | ✅ | ✅ |
| Unapproved / suspended business | ❌ | ❌ | ✅ own | ❌ | ✅ |
| Vehicle public fields (model, photos, price) | ✅ approved only | ✅ | ✅ | public only | ✅ |
| Registration number, vehicle documents | ❌ | ❌ (plate shown after confirmation) | ✅ | ❌ | ✅ |
| Customer name and phone | ❌ | ✅ own | ✅ only for customers with a booking at this business | ❌ | ✅ (audited) |
| Customer KYC documents | ❌ | ✅ own | ✅ **only during an eligible booking window**, via a 5-min signed URL, audited | ❌ | ✅ (audited, reason required) |
| Bookings | ❌ | ✅ own | ✅ own business | ❌ | ✅ |
| Payments | ❌ | ✅ own | ✅ own business | ❌ | ✅ |
| Commission ledger | ❌ | ❌ | ✅ own | ❌ | ✅ |
| Audit logs | ❌ | ❌ | ✅ own business (P2) | ❌ | ✅ (super_admin) |

KYC eligibility window: from booking creation (`pending_owner`) until **30 days after** `completed`/`cancelled`. Outside it, owners see only the verification **status**.

## 4. Lifecycle of a business

```mermaid
stateDiagram-v2
  [*] --> draft: owner signs up
  draft --> submitted: submit for review
  submitted --> under_review: admin opens
  under_review --> approved
  under_review --> changes_requested
  under_review --> rejected
  changes_requested --> submitted: owner resubmits
  approved --> suspended: admin action
  suspended --> approved: reinstated
  rejected --> [*]
```

### What owners can do before approval (Workflow A rule)

| Capability | draft / submitted / changes_requested | approved | suspended |
|---|---|---|---|
| Edit business profile, branches | ✅ | ✅ (some fields re-trigger review) | ❌ read-only |
| Add vehicles, photos, pricing | ✅ | ✅ | ❌ |
| Walk-in / phone bookings | ✅ | ✅ | ✅ existing only |
| Appear in search / public profile | ❌ | ✅ | ❌ |
| Receive marketplace bookings | ❌ | ✅ | ❌ (confirmed bookings continue, see below) |
| Invite staff | ❌ | ✅ | ❌ |

**Fields that re-trigger review after approval:** legal name, GSTIN, a new branch address, and replaced verification documents. The business stays live while the change is reviewed. The changed field shows its old value publicly until the change is approved.

**Suspension behaviour:** listings are hidden immediately and pending requests auto-reject with a notification. Confirmed future bookings are **not** cancelled automatically. The admin chooses either "honour existing bookings" or "cancel and notify customers" when suspending.

---

## 5. Workflow A — Rental business registration

```mermaid
sequenceDiagram
  autonumber
  actor O as Owner
  participant OA as Owner app
  participant API
  participant DB
  participant W as Worker
  actor A as Admin
  O->>OA: Sign up (phone OTP + email)
  OA->>API: POST /v1/auth/otp/verify (audience=owner)
  O->>OA: Create business, add branch (map pin)
  OA->>API: POST /v1/owner/businesses, POST …/branches
  O->>OA: Upload documents
  OA->>API: POST …/uploads (presign) → PUT to Supabase Storage (signed upload URL) → POST …/documents
  O->>OA: Add vehicles, rate plans, photos
  O->>OA: Submit for verification
  OA->>API: POST …/submit
  API->>DB: status=submitted, checklist snapshot
  API->>W: enqueue notify.admin.new_application
  A->>API: GET /v1/admin/businesses?status=submitted
  A->>API: POST …/review {decision: approve}
  API->>DB: status=approved, approved_at, audit_log
  API->>W: enqueue notify.owner.approved, search.refresh
  Note over DB: Listings become discoverable
```

The submit endpoint validates **completeness** (an approved checklist must be satisfiable) and returns a list of missing items rather than a generic error.

## 6. Workflow B — Customer vehicle discovery

1. The customer opens `vandygo.com`. The city defaults to Pondicherry (from the last choice or IP; never forced).
2. They pick pickup and return date-time (defaults: tomorrow 10:00 → +1 day, IST) and an optional category.
3. `GET /v1/public/search` runs **one SQL query** (see [08](08-marketplace-search-and-ranking.md)) that:
   - restricts to approved businesses, active branches, and listed vehicles with valid documents;
   - restricts to the city, or to a radius around a point (PostGIS);
   - removes any unit with an active occupancy overlapping `[pickup, return + buffer)`;
   - groups free units into **offers** (branch × model × rate plan) with `available_units`;
   - computes each offer's total price for the exact period with the pricing engine (SQL estimate plus exact TypeScript recomputation for the visible page);
   - sorts (recommended, price, rating or distance) and paginates with a cursor.
4. The customer compares up to 4 offers, opens a business profile and selects an offer.
5. The offer detail page calls `POST /v1/public/quotes`, which **re-checks availability** and returns a signed quote valid for 10 minutes.

Search results are a **snapshot**. The booking step re-validates everything inside a transaction.

## 7. Workflow C — Booking

```mermaid
sequenceDiagram
  autonumber
  actor C as Customer
  participant API
  participant DB
  participant W as Worker
  actor O as Owner
  C->>API: POST /v1/me/bookings {quoteId, Idempotency-Key}
  API->>API: verify quote signature, re-price, validate KYC/age
  API->>DB: BEGIN
  API->>DB: release expired holds for candidate units
  loop each candidate unit (savepoint)
    API->>DB: INSERT vehicle_occupancies (period, hold_expires_at)
    alt exclusion violation 23P01
      DB-->>API: conflict → rollback to savepoint, next unit
    else success
      DB-->>API: unit secured
    end
  end
  API->>DB: INSERT bookings, booking_charges, status_history
  API->>DB: COMMIT
  alt instant booking
    API-->>C: 201 status=confirmed
    API->>W: notify owner + customer
  else owner approval
    API-->>C: 201 status=pending_owner (respond_by)
    API->>W: notify owner (SMS/WhatsApp), schedule expiry job
    O->>API: POST …/bookings/{id}/accept
    API->>DB: BEGIN; SELECT … FOR UPDATE; hold still valid?; status=confirmed; clear hold_expires_at; COMMIT
    API->>W: notify customer
  end
  Note over W: If respond_by passes: status=expired, occupancy released, customer notified
```

**Activation conditions:** a booking becomes `active` only when the owner records the pickup inspection. In P2 with online payments, `confirmed` also requires the advance payment to be captured. Until then the status is `awaiting_payment` with a 15-minute hold.

**Reservation expiry and inventory release:** the full rules (holds, the lazy-release plus sweeper strategy, late payments after expiry) are in [12 §5](12-booking-and-availability-engine.md#5-hold-expiry-and-inventory-release).

## 8. Workflow D — Vehicle return

1. The owner opens the active booking and taps **Record return**.
2. They enter the odometer and fuel level and take photos (at least 4 angles; optional in the MVP, required in P2).
3. The system computes:
   - km driven = return odometer − pickup odometer; extra km = max(0, driven − included km);
   - late fee = hours late beyond grace × hourly late fee, capped at one day's rent;
   - fuel and damage charges entered by the owner (damage needs a photo and a description).
4. The settlement summary shows rental paid, extra charges, deposit held, deductions and **refundable deposit**.
5. The owner records the deposit refund (cash, UPI or partial) and the extra payments collected.
6. In one transaction: status → `completed`, `actual_return_at` set, the occupancy period **shrunk** to `[start, actual_return + buffer)` so the vehicle frees up immediately, and commission accrued (marketplace bookings only).
7. The worker notifies the customer with the settlement summary and opens the review window (30 days).
8. If the customer disputes a deduction, they open a dispute (P2) or contact support (MVP).

## 9. Notification matrix (MVP)

| Event | Customer | Owner | Admin | Channels |
|---|---|---|---|---|
| Booking request created | ✅ "Request sent" | ✅ "New request, respond by hh:mm" | | In-app, SMS (owner), email |
| Booking confirmed | ✅ | ✅ (instant) | | In-app, SMS, email |
| Booking rejected / expired | ✅ with alternatives | ✅ (expired: reminder of SLA impact) | | In-app, SMS |
| Owner response reminder (T−15 min) | | ✅ | | SMS |
| Pickup reminder (T−12 h) | ✅ | ✅ daily digest | | In-app, SMS |
| Return reminder (T−2 h) | ✅ | | | SMS |
| Overdue return | ✅ | ✅ | | SMS |
| Booking completed + settlement | ✅ | | | In-app, email |
| Business submitted | | | ✅ | Email |
| Business approved / changes requested | | ✅ | | In-app, email, SMS |
| Vehicle document expiring (30/7/1 days) | | ✅ | | In-app, email |

From Phase 2, WhatsApp template messages replace SMS for owners. Pondicherry shops already live on WhatsApp.
