# 03 — Application Architecture

This document covers how the code is organised, which technologies are used and why, and the architecture decision records (ADRs) behind the choices. It is optimised for **one developer** who has to build, run and support the system.

---

## 1. Summary of the decision

| Concern | Decision |
|---|---|
| Overall style | **Modular monolith**: one API codebase (deployed as `api`, `admin-api` and `jobs` serverless projects), one database |
| Frontends | **Three separate Next.js (App Router) apps** in a pnpm + Turborepo monorepo |
| Backend | **Dedicated API app** (Hono on Node.js 22 LTS) used by all three frontends |
| Domain logic | `packages/core`, framework-free TypeScript, unit-testable |
| Database | **Supabase Postgres** (Mumbai, `ap-south-1`) with `postgis`, `btree_gist`, `citext`, `pgcrypto`, `pg_cron`. Used as plain Postgres: no Supabase Auth, Data API disabled |
| ORM / query layer | **Drizzle ORM** with hand-written SQL migrations for constraints and RLS |
| Validation / contracts | **Zod** schemas shared by API and frontends; typed client generated from OpenAPI |
| Auth | **Better Auth** (phone OTP, sessions in Postgres, TOTP for admins), behind our own wrapper |
| Background jobs | **`vg.jobs` table** (transactional outbox + `SKIP LOCKED` queue) drained by a **Vercel Cron** every minute; SQL-only sweeps on **Supabase `pg_cron`**; no Redis (ADR-0012) |
| Object storage | **Supabase Storage** (same Mumbai project): public bucket `vg-public` for images, private bucket `vg-private` for KYC and documents, accessed only from the API with the service key |
| UI | Tailwind CSS v4 + shadcn/ui in a shared `packages/ui` |
| PDFs | `@react-pdf/renderer` in a job handler (P2) |
| Notifications | MSG91 (SMS OTP, DLT), Amazon SES (email), WhatsApp Cloud API (P2) |
| Payments | MVP: offline recording only. P2: Razorpay **or** Cashfree with marketplace split settlement |
| Hosting | **Vercel** (`bom1`): 3 frontends + `api`, `admin-api`, `jobs` projects. **Supabase** (`ap-south-1`): Postgres + Storage. Cloudflare DNS optional (ADR-0012) |
| Observability | Sentry, structured logs (pino), uptime checks |

## 2. Monorepo layout

```
vandygo/
├─ apps/
│  ├─ customer/          Next.js 16 — vandygo.com
│  ├─ owner/             Next.js 16 — owners.vandygo.com
│  ├─ admin/             Next.js 16 — admin.vandygo.com
│  ├─ api/               Hono — api.vandygo.com & admin-api.vandygo.com
│  │   └─ src/
│  │      ├─ routes/public/   search, quotes, business profiles
│  │      ├─ routes/me/       customer self-service
│  │      ├─ routes/owner/    /owner/businesses/:businessId/*
│  │      ├─ routes/admin/    mounted only when ROUTES=admin
│  │      ├─ routes/webhooks/ payment, WhatsApp
│  │      ├─ middleware/      auth, tenant context, rate limit, idempotency, errors
│  │      └─ server.ts
│     (ROUTES=jobs → /internal/cron/* for Vercel Cron: job drain + scheduled tasks)
├─ packages/
│  ├─ core/              domain services — NO http, NO next, NO react
│  │   ├─ availability/  reserve(), release(), extend(), reassign()
│  │   ├─ booking/       state machine, commands, policies
│  │   ├─ pricing/       quote engine (pure functions)
│  │   ├─ business/      onboarding, verification
│  │   ├─ fleet/
│  │   ├─ money/         payments, deposits, commission
│  │   ├─ trust/         reviews, reports
│  │   └─ authz/         permission matrix, policy checks
│  ├─ database/          drizzle schema, migrations/*.sql, rls/*.sql, seed/
│  ├─ contracts/         zod request/response schemas, error codes, OpenAPI generator, typed client
│  ├─ ui/                shadcn components, tokens, charts, calendar
│  ├─ notifications/     templates (en, ta), channel adapters
│  └─ config/            tsconfig, eslint, tailwind preset
├─ docs/
├─ turbo.json
└─ pnpm-workspace.yaml
```

### Dependency rules (enforced with `eslint-plugin-boundaries`)

```
apps/customer|owner|admin  →  contracts, ui              (never core, never database)
apps/api                   →  core, contracts, database, notifications
packages/core              →  database (via repository interfaces), contracts (types only)
packages/ui                →  nothing app-specific
```

**The frontends never import the database package.** They hold no database credentials, so a compromised frontend deployment cannot read data directly.

## 3. Evaluation: separate Next.js apps vs. one app with route groups

| Criterion | (1) Separate apps in a monorepo | (2) One app, route groups |
|---|---|---|
| **Security isolation** | ✅ Admin code and bundles never ship to the customer domain. Separate cookies, origins and CSP. | ⚠️ One origin. Admin JS chunks exist on the public deployment. Middleware mistakes expose routes. |
| **Independent deployment** | ✅ Deploy the owner app without touching checkout | ❌ Every deploy ships everything |
| **Blast radius** | ✅ A broken admin build cannot take down the marketplace | ❌ Shared |
| **Performance** | ✅ The customer bundle is lean, with no dashboard libraries | ⚠️ Needs careful code-splitting |
| **Code sharing** | ✅ Via `packages/ui` and `packages/contracts` | ✅ Trivial |
| **Setup cost** | ⚠️ About 1 extra day for Turborepo + 3 Vercel projects | ✅ Lowest |
| **Different auth policies** | ✅ Natural: OTP for customers, OTP+password for owners, TOTP for admins | ⚠️ Conditional logic everywhere |
| **Future mobile app / partner API** | ✅ The API already exists | ⚠️ Needs extraction later |

**Recommendation: (1) separate apps.** The extra setup is a one-time cost of about a day with Turborepo, and it buys real security isolation for KYC and admin functions.

## 4. Evaluation: where the backend lives

| Option | Pros | Cons | Verdict |
|---|---|---|---|
| Server Actions / Route Handlers inside each Next app | No extra service | Business rules duplicated or imported into 3 apps. Database credentials in 3 deployments. Webhooks have no natural home. Serverless cold starts. Connection-pool pressure on Postgres. | ❌ |
| **Dedicated API app (Hono on Node)** | One authorisation point, one place for DB credentials, reusable by future mobile apps; deploys as serverless functions (ADR-0012) | One more deployable | ✅ **Chosen** |
| NestJS API | Batteries included | Heavier, decorator-based, slower to iterate solo | ❌ |
| Separate microservices | Independent scaling | Massive overhead for one developer, distributed transactions across the booking boundary | ❌ |

Frontends still use Next.js **server components** for SEO-critical public pages (search, shop profiles, vehicle pages). They fetch from the API on the server with ISR caching and never touch the database. Authenticated dashboards are mostly client-rendered with TanStack Query against the API.

## 5. Technology evaluations

### 5.1 ORM: Prisma vs Drizzle

| Need | Prisma | Drizzle |
|---|---|---|
| `tstzrange` columns | ❌ `Unsupported("tstzrange")`, raw queries only | ✅ Custom type, typed |
| `EXCLUDE USING gist` constraints | ❌ Not modelled; raw migration | ⚠️ Raw SQL migration (fine) |
| PostGIS `geography` | ❌ Unsupported type | ✅ Custom type / `sql` helper |
| Row-Level Security with `SET LOCAL` per transaction | ⚠️ Possible via `$transaction` + raw | ✅ Straightforward |
| Catching SQLSTATE `23P01` on a savepoint | ⚠️ Awkward | ✅ Direct access to driver errors |
| Runtime weight / serverless | Heavier (query engine) | Thin |
| Maturity / docs | Very mature | Mature enough, SQL-first |

**Decision: Drizzle.** The core of this product (range types, exclusion constraints, PostGIS, RLS) is exactly where Prisma is weakest. Constraints and RLS policies live in **plain SQL migration files** that are code-reviewed like application code ([05-database-schema.sql](05-database-schema.sql) is the source).

### 5.2 Authentication

| Option | Fit |
|---|---|
| Clerk / Auth0 | Fast, but phone-OTP pricing in India and identity data hosted outside India are drawbacks. Vendor lock-in for the user table. |
| Supabase Auth | Good, but couples us to Supabase and its RLS model built around `auth.uid()` |
| Auth.js | Weak for phone OTP plus multiple audiences |
| **Better Auth** | TypeScript, self-hosted, sessions in our Postgres, has phone-number OTP, two-factor (TOTP) and organisation plugins |
| Hand-rolled | Full control, but more security surface |

**Decision:** Better Auth, wrapped behind `packages/core/identity` so it can be swapped. SMS delivery uses our own MSG91 adapter. *Check plugin capabilities against the current Better Auth release at implementation time. If they fall short, a hand-rolled OTP and session module (about 3 days) is the fallback, and the database schema in [05](05-database-schema.sql) already supports it.*

### 5.3 Background jobs: jobs table + crons (was pg-boss vs BullMQ)

Needs: delayed jobs (expire a hold at `respond_by`), cron (document expiry scan, rating aggregation), retries, and notifications. Volume at pilot is far below 10 jobs per second.

~~Decision: pg-boss.~~ **Superseded by ADR-0012 (Vercel + Supabase hosting).** There is no long-running process to run a pg-boss worker, so:

- **Queue:** a small `vg.jobs` table (`queue, payload, run_at, attempts, max_attempts, locked_until, last_error, singleton_key`). Jobs are **inserted in the same transaction** as the domain change (transactional outbox), and claimed with `FOR UPDATE SKIP LOCKED`. Exponential backoff, dead-lettering after `max_attempts`. About 150 lines of code in `packages/core/jobs`, fully tested.
- **Drain:** a Vercel Cron calls `jobs.vandygo.com/internal/cron/tick` every minute (Vercel Pro allows per-minute crons; Hobby does not). Each tick drains for up to ~50 s. After a request commits, the API also triggers an immediate best-effort drain with `waitUntil`, so most notifications go out within seconds instead of waiting for the next tick.
- **SQL-only sweeps** (release expired holds, expire overdue requests and enqueue their notifications) run on **Supabase `pg_cron`** every minute, independently of Vercel. Correctness never depends on either cron: availability uses lazy release ([12 §5](12-booking-and-availability-engine.md#5-hold-expiry-and-inventory-release)).

Redis is still not needed.

### 5.4 Why not Redis, Kafka or microservices (explicit justification)

| Typical reason to add | Our situation | Alternative used |
|---|---|---|
| Cache | Search is a single indexed query. ISR caches public pages. | Postgres indexes, Next ISR, CDN |
| Rate limiting | Serverless instances share no memory | Fixed-window counters in Postgres (`vg.rate_limits`, unlogged table) for auth and writes; Vercel Firewall / Cloudflare rules for bulk abuse |
| Distributed locks for booking | Postgres exclusion constraints are stronger and transactional | `EXCLUDE USING gist` |
| Queues | `vg.jobs` table + Vercel Cron | |
| Event streaming | No consumers need it | Domain events written to `vg.jobs` in the same transaction |

**Revisit triggers:** more than 2 API instances (move rate limiting to Postgres or Redis), or sustained more than 200 RPS on search (add read replica first, then cache).

### 5.5 Object storage: Supabase Storage (ADR-0012)

**Decision: Supabase Storage in the same Mumbai project.** It keeps KYC data in India, adds no extra vendor, and supports signed upload URLs and short-lived signed download URLs. Buckets: `vg-public` (public, images, served from Supabase's CDN) and `vg-private` (private; KYC, business documents, agreements). Only the API touches storage, using the service-role key; frontends never get Supabase keys. Storage RLS is not used because there are no Supabase Auth users.

Trade-offs accepted versus S3: no customer-managed KMS keys (encrypted at rest by the provider), no object versioning or object lock. Mitigations: `vg.*_documents` tables keep `file_sha256` and never overwrite keys (new key per upload), and the nightly off-site backup covers the database. Revisit S3 if counsel or a partner requires KMS or object lock for KYC.

### 5.6 Maps

- Customer map views use **OpenStreetMap tiles via MapLibre** (free within usage policy; use a tile provider such as MapTiler's free tier for production traffic).
- Owners set their location by pin-drop. Geocoding is optional.
- Google Maps "Directions" deep links (`https://www.google.com/maps/dir/?api=1&destination=lat,lng`) are free and need no API key.

### 5.7 Payments (P2)

The MVP records offline payments only (cash, UPI to the owner, card at the shop). From P2, online advance payments go through a **licensed payment aggregator's marketplace split product**: Razorpay Route or Cashfree Easy Split. Funds settle to owners through the aggregator, so VandyGo never pools customer money in its own account. Pricing for both is custom, so get quotes from both.[^pg] Details are in [13](13-payment-and-commission-system.md).

## 6. Request lifecycle (API)

```
Cloudflare (TLS, WAF, bot rules)
  → Vercel project per host (api.* = ROUTES=public, admin-api.* = ROUTES=admin, jobs.* = ROUTES=jobs)
    → Hono app
       1. requestId + logger
       2. CORS (exact origin allowlist per host)
       3. rate limiter (per IP + per user, per route class)
       4. session → actor {userId, audience, adminRole?}
       5. route-level guard: requireAudience('owner')
       6. tenant guard: membership(businessId) + permission('bookings.accept')
       7. zod validation (contracts)
       8. idempotency (for POST with Idempotency-Key)
       9. handler → packages/core service
          └─ db.tx(async tx => { SET LOCAL app.* ; ...domain work... ; enqueue jobs })
      10. error mapper → RFC 9457 problem+json
```

## 7. Architecture decision records (ADRs)

ADRs live in `docs/adr/NNNN-title.md` once implementation starts. Initial set:

| ADR | Decision | Status |
|---|---|---|
| 0001 | Modular monolith with dedicated API | Proposed |
| 0002 | Three separate Next.js apps in a Turborepo | Proposed |
| 0003 | Drizzle over Prisma for range types, exclusion constraints and PostGIS | Proposed |
| 0004 | A unified `vehicle_occupancies` table with a GiST exclusion constraint as the single availability source | Proposed |
| 0005 | Offer-based booking with atomic unit allocation (MR-02) | Proposed |
| 0006 | ~~pg-boss for jobs~~ superseded by 0012 | Superseded |
| 0007 | Money as `bigint` paise; prices tax-inclusive | Proposed |
| 0008 | RLS as defence in depth on tenant and PII tables | Proposed |
| 0009 | Owners hold deposits in the MVP; no platform-held funds | Proposed |
| 0010 | Admin API served on a separate hostname from the same image | Proposed |
| 0011 | Pending requests hold inventory with a short owner SLA | **Accepted** (D3) |
| 0012 | Vercel (frontends + API as serverless functions, `bom1`) + Supabase (Postgres + Storage, `ap-south-1`); jobs table + Vercel Cron + `pg_cron`; Better Auth kept (not Supabase Auth); Supavisor transaction pooler with custom least-privilege roles | **Accepted** (D6) |

### 7.1 ADR-0012 details: running on Vercel + Supabase

| Topic | Decision | Why / trade-off |
|---|---|---|
| API runtime | Hono on Vercel Functions (Node.js runtime, region `bom1`), same code as before; three projects from `apps/api`: `api` (ROUTES=public), `admin-api` (ROUTES=admin), `jobs` (ROUTES=jobs, crons) | Keeps the admin surface on a separate hostname and DB role. No servers to patch. Cold starts of a few hundred ms are acceptable for this traffic. |
| DB connections | Runtime: Supavisor **transaction** pooler (port 6543), `postgres.js` with `prepare: false`, `max: 1` per function instance. Migrations: direct/session connection (5432) | Serverless needs a pooler. `set_config(..., true)` is transaction-local, so RLS context is safe in transaction mode. |
| DB roles | Our own `vandygo_api`, `vandygo_admin`, `vandygo_worker` (all NOBYPASSRLS; admin/jobs get explicit `platform_full` policies) created by migration 0001; migrations run as the Supabase project owner `postgres` over the direct connection; pooler username `role.<project-ref>` | Least privilege as designed; Supabase's `postgres`/`service_role` are never used by the app at runtime. |
| Supabase Data API | **Disabled** in project settings; schema `vg` never exposed; `anon`/`authenticated` have no grants on `vg` | We don't use PostgREST; closing it removes an attack surface. |
| Auth | Better Auth (unchanged) | Supabase Auth would need a Send-SMS hook for MSG91/DLT, has one user pool across our three audiences, and its RLS model (`auth.uid()`) differs from ours. Keeping Better Auth avoids vendor coupling. |
| Scheduling | Vercel Cron (per-minute, requires Pro) for TS jobs; `pg_cron` for SQL sweeps | See 5.3. |
| Local dev without Docker | Dev Supabase project (free tier) as the dev database; tests run against `TEST_DATABASE_URL`, which CI provides from a PostGIS service container | This machine has no Docker. If Docker is installed later, `docker compose up db` provides an equivalent local database. |
| Backups | Supabase daily backups (Pro, 7 days) + nightly `pg_dump` from a GitHub Actions schedule, encrypted, stored off-site | PITR is a paid add-on and is not needed at pilot. RPO ≈ 24 h at pilot, revisit before scale. |

## 8. Scaling path (when, not now)

| Stage | Load | Change |
|---|---|---|
| Pilot | < 1k searches/day | Vercel Pro + Supabase Pro (Micro compute) |
| City-level | ~50k searches/day | Supabase compute Small/Medium; watch pooler connection limits; move heavy jobs to a dedicated queue |
| Multi-city | ~500k searches/day | PG read replica for search; materialised offer index refreshed on writes; CDN-cached search for common queries |
| National | | Consider splitting Search into its own service only if the replica is saturated. Partition `vehicle_occupancies` by city. |

[^pg]: Razorpay Route: <https://razorpay.com/route/>. Cashfree Easy Split: <https://www.cashfree.com/easy-split/split-payment-gateway/> and <https://www.cashfree.com/docs/payments/split/overview>. Pricing on both is negotiated; neither publishes a fixed Route/Split rate (checked 2026-12-03).
