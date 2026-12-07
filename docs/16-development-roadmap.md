# 16 — Development Roadmap

Assumptions: **one full-time developer**, about 30 productive hours a week. Estimates include tests. A 20% buffer is built into each milestone. Validation ([21](21-customer-validation-plan.md)) runs **in parallel** with M0–M1, so the build can change course before the expensive parts.

---

## 1. Timeline overview

```mermaid
gantt
  dateFormat YYYY-MM-DD
  title VandyGo MVP (indicative; starts on approval)
  section Validation
  30-day validation (interviews, pilot sign-ups) :v1, 2027-01-04, 30d
  section Build
  M0 Foundations                 :m0, 2027-01-04, 10d
  M1 Identity & business onboarding :m1, after m0, 15d
  M2 Fleet, pricing, availability engine :m2, after m1, 20d
  M3 Search & discovery          :m3, after m2, 15d
  M4 Booking lifecycle           :m4, after m3, 20d
  M5 Admin, notifications, trust :m5, after m4, 15d
  M6 Operations: pickup/return, payments, reviews :m6, after m5, 15d
  M7 Pilot hardening & launch    :m7, after m6, 10d
  section Pilot
  Pilot with 5 shops             :p1, after m7, 90d
```

The total build is about **24 weeks** (≈ 6 months) to pilot launch. Calendar dates are illustrative and should be reset on approval.

## 2. Milestones

### M0 — Foundations (2 weeks)
**Outcome:** a deployable skeleton with CI, database and observability.
- Turborepo + pnpm workspace; `apps/{customer,owner,admin,api}`, `packages/{core,database,contracts,ui,notifications,config}`
- TypeScript strict, ESLint (with boundaries), Prettier, Vitest, Playwright skeleton
- Local dev against a Supabase dev project (no Docker needed); optional `docker compose up db` for a local PostGIS
- Drizzle setup and the first migrations (extensions, identity, catalog)
- Hono API with request id, logging, error mapper (problem+json), health check
- Staging environment: Supabase staging project + 6 Vercel projects (`bom1`)
- GitHub Actions: lint, typecheck, unit, integration (Testcontainers), build, deploy staging
- Sentry in all apps
- **Exit:** `GET /health` on staging; a migration runs in CI; three "hello" apps deployed on their subdomains

### M1 — Identity & business onboarding (3 weeks)
- OTP auth (MSG91 adapter + console adapter), audience-bound sessions, admin TOTP
- `packages/core/authz` permission matrix + tests
- RLS policies + transaction context helper + T-ISO test harness
- Businesses, branches (map pin, hours), rental policies (templates), documents (presigned upload pipeline, private bucket, EXIF strip)
- Owner onboarding checklist UI; submit for verification
- Admin: login, verification queue and review (approve / request changes / reject)
- **Exit:** an owner can sign up, complete onboarding and be approved by the admin, end to end on staging

### M2 — Fleet, pricing & availability engine (4 weeks) ⭐ critical path
- Catalog seed (categories, brands, popular Indian 2W/4W models)
- Vehicles: CRUD, bulk add units, photos (public bucket + CDN + WebP), documents with expiry
- Rate plans + rules; `packages/core/pricing` with property-based tests (fast-check); live preview
- `vehicle_occupancies` with the exclusion constraint; `availability.reserve/release/extend/reassign/block`
- **Concurrency test suite T-CONC** (must pass before M4 starts)
- Owner calendar (read + blocks + reassign)
- **Exit:** T-CONC green; the owner can model a real shop's fleet and pricing

### M3 — Search & discovery (3 weeks)
- Search SQL + pricing + ranking r1 + cursor pagination
- Public endpoints: cities, catalog, search, offers, shop profile, reviews
- Customer app: home, results (list + map), filters, sort, compare, shop profile, offer detail, quote
- SEO landing pages; ISR; CDN caching headers
- Load test search with k6 on seeded data (5k vehicles)
- **Exit:** a customer can find and compare real pilot-shop vehicles on staging; search p95 < 400 ms

### M4 — Booking lifecycle (4 weeks) ⭐ critical path
- Quotes (signed), booking create (instant + request), idempotency keys
- State machine + transitions; status history; `vg.jobs` handlers (expire, reminders); `pg_cron` sweeper
- Customer: checkout, confirmation/pending screens, my bookings, booking detail, cancel with preview
- Owner: requests inbox with countdown, accept/reject, walk-in booking, extend, cancel, no-show
- DL upload + owner KYC view through the audited function
- **Exit:** full booking flows on staging; T-CONC, T-EXP and T-CANCEL suites green

### M5 — Admin, notifications & trust (3 weeks)
- Notification service: in-app inbox, SMS (DLT templates), email (SES); notification matrix ([02 §9](02-marketplace-architecture.md#9-notification-matrix-mvp))
- Admin: bookings monitor, customers, listing moderation, reports queue, catalog CRUD, settings, audit log viewer
- Business suspension flow
- **Exit:** every MVP notification is delivered on staging; the admin can operate the marketplace

### M6 — Operations: pickup/return, payments, reviews (3 weeks)
- Pickup and return wizards (photos, odometer, fuel, charges, settlement)
- Payments, deposits and refunds recording; balances
- Commission ledger accrual (0% founding plan)
- Reviews + owner reply + eligibility trigger; rating aggregation job; ranking signals job
- Owner analytics (basic), Today screen
- **Exit:** a full rental lifecycle from search to review works end to end

### M7 — Pilot hardening & launch (2 weeks)
- Security review (OWASP ASVS L1 checklist), dependency audit, headers, rate limits, Turnstile
- Backups and a **restore drill**; runbooks; integrity check job alerts
- Legal pages (reviewed), grievance officer page, privacy notice
- Production environment, data seeding for pilot shops, owner training sessions (in person)
- Accessibility pass (axe + manual)
- **Exit:** production launch with the first 5 shops

## 3. Phase 2 (after pilot results; about 3–4 months)

1. Online advance payments (Razorpay Route or Cashfree Easy Split) + reconciliation
2. WhatsApp Business API notifications for owners and customers
3. Rental agreement PDF + e-acceptance
4. Staff accounts and multi-branch UI
5. Customer booking modification requests; disputes module
6. Commission invoicing automation; Pro subscription
7. Tamil localisation; PWA push notifications
8. Maintenance module; full analytics; demand heatmap for owners

## 4. Phase 3 (expansion)

Second city (a Tamil Nadu or Kerala tourist town, chosen by validation-style demand research), delivery distance bands, add-ons, automated DL verification, partner API, and native apps only if PWA retention proves insufficient.

## 5. Critical path and risk buffers

- **M2 and M4** carry the core risk (availability and concurrency). They get the largest buffers, and T-CONC is a hard gate.
- **DLT registration** (external, 1–2 weeks) must start in M0 to be ready for M5.
- **Validation results** at day 30 can re-order M3–M6. For example, if owners need walk-in tooling before marketplace demand, the owner app is pulled forward.

The detailed milestone and issue breakdown is in [github/milestones.md](github/milestones.md) and [github/issues.md](github/issues.md).
