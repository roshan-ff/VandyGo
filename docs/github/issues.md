# GitHub Issues (MVP backlog)

Each issue is written so that it can be pasted into GitHub as-is. Format: **ID · Title** · labels · estimate (ideal days) · acceptance criteria. "Refs" point to the requirement, design and test IDs in the docs.

---

## M0 — Foundations

**VG-001 · Initialise Turborepo + pnpm monorepo** · `area:infra type:chore priority:p0` · 1d
- [ ] `apps/{customer,owner,admin,api}` and `packages/{core,database,contracts,ui,notifications,config}` scaffolded
- [ ] TypeScript strict, shared tsconfig; `turbo run build lint typecheck test` works
- Refs: 03 §2

**VG-002 · ESLint boundaries + Prettier** · `area:infra` · 0.5d
- [ ] Frontends cannot import `core`/`database` (lint error); `core` cannot import `next`/`react`/`hono`

**VG-003 · Local dev setup** · `area:infra` · 1d
- [ ] `pnpm dev` runs all apps against the dev Supabase project; optional `docker-compose.yml` (PostGIS) for offline work; console SMS/email adapters; seed command

**VG-004 · Drizzle + migration runner with raw SQL support** · `area:db priority:p0` · 1.5d
- [ ] Ordered hand-written `.sql` migrations (immutable, checksummed, advisory-locked) mirrored by a Drizzle schema with a drift test; `migrate` runs as the DB owner over the direct connection
- [ ] Migration 0001: extensions, schema `vg`, enums, identity and catalog tables

**VG-005 · Hono API skeleton** · `area:api priority:p0` · 1.5d
- [ ] requestId, pino with PII redaction, problem+json error mapper, `/health`, `ROUTES=public|admin` mounting
- [ ] Transaction helper `db.tx(ctx, fn)` that sets `app.user_id` / `app.business_ids` via `set_config(..., true)`

**VG-006 · Contracts package + typed client** · `area:api` · 1d
- [ ] Zod schemas → OpenAPI 3.1 generation → typed fetch client used by the frontends

**VG-007 · Testing infrastructure** · `type:test priority:p0` · 1.5d
- [ ] Vitest workspaces; Testcontainers PostGIS with migrations applied once per run; factories; Playwright skeleton

**VG-008 · CI pipeline (GitHub Actions)** · `area:infra priority:p0` · 1d
- [ ] PR: lint, typecheck, unit, integration, build (affected). main: + image build to GHCR + staging deploy

**VG-009 · Staging infrastructure** · `area:infra` · 1.5d
- [ ] Supabase staging project (Mumbai; verify `postgis`, `btree_gist`, `pg_cron`; Data API off) + DB roles; 6 Vercel projects in `bom1`; domains; Vercel Cron → jobs
- Refs: 18 §3

**VG-010 · Sentry + uptime monitoring** · `area:infra` · 0.5d

## M1 — Identity & business onboarding

**VG-011 · OTP authentication (request/verify) with rate limits** · `area:api area:security priority:p0` · 2d
- [ ] Limits per phone/IP; attempt counting; always-202 on request; console + MSG91 adapters
- Refs: BR-01, 07 §2

**VG-012 · Audience-bound sessions** · `area:security priority:p0` · 1.5d
- [ ] Cookies `vg_c`/`vg_o`/`vg_a`; hashed tokens; audience guard; logout and revoke-all; T-ISO-06

**VG-013 · Admin auth: password + mandatory TOTP** · `area:admin area:security` · 1.5d

**VG-014 · Authz permission matrix in core** · `area:api priority:p0` · 1d
- [ ] Table-driven roles → permissions; unit test for every cell

**VG-015 · RLS policies + tenant isolation harness** · `area:db area:security priority:p0 risk:privacy` · 2d
- [ ] Policies from 05; auto-generated T-ISO-01 across all owner routes; T-ISO-03 at the database layer

**VG-016 · Upload pipeline (presign, verify, EXIF strip, WebP)** · `area:api area:worker` · 2d
- [ ] Presigned PUT with size/type limits; post-upload magic-byte and SHA-256 check; worker re-encode

**VG-017 · Business create/edit + slug** · `area:api area:owner` · 1d
**VG-018 · Branch with map pin, hours and closures** · `area:owner` · 2d
**VG-019 · Rental policy templates + editor** · `area:owner` · 1d
**VG-020 · Business documents upload + list** · `area:owner` · 1d
**VG-021 · Onboarding checklist UI + submit with `missing[]`** · `area:owner` · 1.5d (Refs: T-VER-02)
**VG-022 · Admin verification queue + review screen + checklist** · `area:admin` · 2.5d (Refs: 11 §4). Includes the optional permit review that sets `rental_permit_status` / `valid_until`, the admin-only permit column, filter and report, and the nightly `permits.expire` job (D2).
**VG-023 · Business status transitions + review history** · `area:api` · 1d (Refs: T-VER-03/04)
**VG-024 · Owner app shell (layout, nav, business switcher, theming)** · `area:owner area:ui` · 2d

## M2 — Fleet, pricing & availability engine

**VG-025 · UI tokens + core components (Button, Price, StatusBadge, EmptyState, ErrorState)** · `area:ui` · 2d
**VG-026 · Catalog seed: categories, brands, popular models** · `area:db` · 1d
**VG-027 · Vehicles CRUD + bulk add identical units** · `area:owner area:api` · 2.5d (Refs: MR-02)
**VG-028 · Registration number normalisation + platform-wide uniqueness** · `area:api` · 0.5d (Refs: T-VER-07)
**VG-029 · Vehicle photos (offer gallery) + documents with expiry** · `area:owner` · 1.5d
**VG-030 · Rate plans + rules CRUD** · `area:owner area:api` · 2d
**VG-031 · Pricing engine (`core/pricing`) + property tests** · `area:api priority:p0 risk:money` · 3d
- [ ] Hourly/daily/weekly/monthly paths, IST day boundaries, grace, rule priority, rounding; T-PRICE suite
**VG-032 · Live price preview** · `area:owner` · 1d
**VG-033 · `vehicle_occupancies` + exclusion constraint + `release_expired_holds()`** · `area:db priority:p0 risk:concurrency` · 1.5d
**VG-034 · Availability service: reserve (savepoint unit loop), release, extend, reassign, block** · `area:api priority:p0 risk:concurrency` · 3d
**VG-035 · T-CONC suite (01–09) incl. randomized model-based test** · `type:test priority:p0 risk:concurrency` · 3d
- [ ] **Hard gate for M4**
**VG-036 · Owner calendar (Gantt) read view** · `area:owner area:ui` · 3d
**VG-037 · Blocks (maintenance/manual) with conflict listing** · `area:owner` · 1d (Refs: T-CONC-04)
**VG-038 · Nightly integrity check job** · `area:worker` · 1d (Refs: 12 §7)

## M3 — Search & discovery

**VG-039 · Search SQL + eligibility + availability** · `area:api priority:p0` · 2.5d (Refs: 08 §3, T-SRCH-01…06)
**VG-040 · Ranking r1 + sorts + diversity + cursor pagination** · `area:api` · 2d (Refs: T-SRCH-08/10)
**VG-041 · Public endpoints: cities, catalog, offers, shop profile, reviews** · `area:api` · 1.5d. Public DTOs exclude permit and registration-type fields; contract test T-API-PERMIT (D2).
**VG-042 · Signed quotes endpoint** · `area:api risk:money` · 1d
**VG-043 · Customer home + search bar (IST date-time picker)** · `area:customer` · 2d
**VG-044 · Results list + filters sheet + sort** · `area:customer` · 2.5d
**VG-045 · Map view (MapLibre, clustered pins)** · `area:customer` · 1.5d
**VG-046 · Compare tray + compare page** · `area:customer` · 1.5d
**VG-047 · Shop profile page** · `area:customer` · 1.5d
**VG-048 · Offer detail + quote breakdown** · `area:customer` · 1.5d
**VG-049 · SEO landing pages + structured data + sitemap** · `area:customer` · 1.5d
**VG-050 · k6 search load test on 5k vehicles** · `type:test` · 1d (Refs: T-SRCH-11)

## M4 — Booking lifecycle

**VG-051 · Idempotency middleware + table** · `area:api priority:p0` · 1d (Refs: T-CONC-07)
**VG-052 · Booking create command (instant + request), withBusinessScope** · `area:api priority:p0 risk:concurrency` · 3d
**VG-053 · Transition engine + status history + audit** · `area:api priority:p0` · 2d
**VG-054 · Job handlers: expire, reminders; `pg_cron` sweeper** · `area:worker` · 1.5d (Refs: T-EXP)
**VG-055 · Accept / reject (FOR UPDATE, expiry race)** · `area:api` · 1d (Refs: T-CONC-03, T-EXP-03)
**VG-056 · Cancellation with policy snapshot + preview** · `area:api risk:money` · 1.5d (Refs: T-CANCEL)
**VG-057 · Extend, reassign, no-show** · `area:api` · 1.5d
**VG-058 · Overdue rental detector** · `area:worker` · 1d (Refs: MR-05)
**VG-059 · Customer OTP gate + checkout flow** · `area:customer` · 2.5d
**VG-060 · Confirmation / pending (countdown) / unavailable / price-changed screens** · `area:customer` · 1.5d
**VG-061 · My bookings + booking detail + cancel** · `area:customer` · 2d
**VG-062 · Customer profile + DL upload** · `area:customer` · 1.5d
**VG-063 · Owner requests inbox + accept/reject UI** · `area:owner` · 1.5d
**VG-064 · Walk-in / phone booking flow (< 30 s target)** · `area:owner` · 2d
**VG-065 · Owner KYC view via audited function + customer access log** · `area:api area:owner risk:privacy` · 1.5d (Refs: T-KYC)
**VG-066 · E2E journeys 1–2** · `type:test` · 1.5d

## M5 — Admin, notifications & trust

**VG-067 · Notification service: inbox + SES + MSG91 (DLT templates)** · `area:worker` · 2.5d
**VG-068 · Notification matrix wiring + templates (en)** · `area:worker` · 1.5d (Refs: 02 §9)
**VG-069 · Customer & owner notification inbox UI** · `area:customer area:owner` · 1d
**VG-070 · Admin overview + queues** · `area:admin` · 1.5d
**VG-071 · Admin bookings monitor + admin cancel** · `area:admin` · 1.5d
**VG-072 · Admin customers (search, suspend, document view with reason)** · `area:admin` · 1.5d
**VG-073 · Listing moderation queue** · `area:admin` · 1d (Refs: T-VER-06)
**VG-074 · Reports (submit + admin queue) + review hide/remove** · `area:admin area:customer` · 1.5d
**VG-075 · Catalog CRUD (cities, localities, categories, brands, models)** · `area:admin` · 1.5d
**VG-076 · Business suspend/reinstate with bookings policy** · `area:admin area:api` · 1d (Refs: T-VER-05)
**VG-077 · Platform settings + audit log viewer** · `area:admin` · 1d
**VG-078 · Document expiry reminders** · `area:worker` · 0.5d

## M6 — Operations, payments, reviews

**VG-079 · Pickup wizard (identity, odometer, fuel, photos, deposit)** · `area:owner` · 2d
**VG-080 · Return wizard + server-computed settlement** · `area:owner area:api risk:money` · 2.5d
**VG-081 · Payments / deposits / refunds recording + balances** · `area:api risk:money` · 2d (Refs: T-PAY-01…03)
**VG-082 · Owner payments page** · `area:owner` · 1d
**VG-083 · Commission plans, assignments, accrual on completion** · `area:api area:admin` · 1.5d (Refs: T-COM)
**VG-084 · Reviews + eligibility trigger + owner reply** · `area:api area:customer` · 1.5d (Refs: T-REV)
**VG-085 · Rating, response-rate and cancellation-rate aggregation jobs** · `area:worker` · 1d
**VG-086 · Owner Today screen** · `area:owner` · 1.5d
**VG-087 · Owner customers list + notes + block** · `area:owner` · 1d
**VG-088 · Owner basic analytics** · `area:owner` · 1.5d
**VG-089 · Postman collection kept in sync with routes** · `type:test` · 0.5d
**VG-090 · E2E journeys 3–6** · `type:test` · 2d

## M7 — Pilot hardening & launch

**VG-091 · Security review (OWASP ASVS L1 checklist), headers, CSP** · `area:security priority:p0` · 2d
**VG-092 · Cloudflare WAF + rate rules + Turnstile on OTP** · `area:security` · 0.5d
**VG-093 · Backups: off-site dump job + restore drill + runbook** · `area:infra priority:p0` · 1.5d
**VG-094 · Production environment + secrets + deploy approval** · `area:infra` · 1.5d
**VG-095 · Legal pages (terms, privacy, grievance officer, ranking explainer)** · `area:docs area:customer` · 1d (+ counsel review)
**VG-096 · Accessibility pass (axe + manual) on key flows** · `area:ui` · 1.5d
**VG-097 · Runbooks (deploy/rollback, restore, breach, kill switches)** · `area:docs` · 1d
**VG-098 · Feature flags: bookings.enabled, kyc.owner_access.enabled** · `area:api` · 0.5d
**VG-099 · Pilot shop data onboarding + owner training materials (EN/TA)** · `area:owner` · 2d
**VG-100 · Launch checklist + go-live** · `priority:p0` · 1d

---

**Total estimate:** ≈ 145 ideal dev-days. At about 6 ideal days per calendar week, plus the 20% buffer, that is about **24 weeks**, consistent with [16](../16-development-roadmap.md).
