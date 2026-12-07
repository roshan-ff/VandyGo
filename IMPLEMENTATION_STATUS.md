# Implementation Status

**Current phase:** 🚧 **M0 — Foundations in progress** (code scaffold done; staging provisioning needs your accounts)
**Last updated:** 2026-12-03

## Planning deliverables

| Deliverable | Status |
|---|---|
| Product overview, business requirements, missing requirements | ✅ Draft |
| Marketplace and application architecture, ADR list | ✅ Draft |
| Database design + SQL schema (exclusion constraints, RLS) | ✅ Draft |
| API specification + Postman collection | ✅ Draft |
| Security, compliance considerations | ✅ Draft (needs legal/CA review) |
| Search and ranking | ✅ Draft |
| Customer / owner / admin app specs | ✅ Draft |
| Booking and availability engine | ✅ Draft |
| Payments and commission | ✅ Draft |
| UI/UX specification | ✅ Draft (design files not started) |
| MVP scope, roadmap, milestones, issues | ✅ Draft |
| Testing strategy | ✅ Draft |
| Deployment guide, cost estimate | ✅ Draft |
| Competitive analysis (cited) | ✅ Draft |
| 30-day validation plan | ✅ Draft |
| Diagrams (architecture, ERD, booking lifecycle) | ✅ Draft |

## Decisions

| # | Decision | Outcome | Doc |
|---|---|---|---|
| D1 | Approve the overall plan and stack | ✅ **Approved 2026-12-03** | All |
| D2 | MR-01: rental permit to list? | ✅ **Decided 2026-12-03 (revised): optional and admin-only.** Never shown to customers; admins track it for risk. BR-69 – BR-73 | [01](docs/01-business-requirements.md#addendum-rental-permits-decision-d2-revised-2026-12-03), [11](docs/11-admin-app-specification.md) |
| D3 | Pending requests hold inventory (short SLA) | ✅ **Approved 2026-12-03** (ADR-0011) | [12 §5](docs/12-booking-and-availability-engine.md#5-hold-expiry-and-inventory-release) |
| D4 | MVP without online payments (owners collect) | ✅ **Approved 2026-12-03** | [13 §2](docs/13-payment-and-commission-system.md#2-phase-plan) |
| D5 | Launch pricing: free pilot → 8% capped at ₹300, marketplace-only | ✅ **Approved 2026-12-03** (validate in interviews) | [13 §6](docs/13-payment-and-commission-system.md#6-monetization-analysis) |
| D6 | Hosting | ✅ **Decided 2026-12-03: Vercel + Supabase** (both Mumbai). ADR-0012 | [18](docs/18-deployment-guide.md), [03 §7.1](docs/03-application-architecture.md) |
| D7 | Brand/domain | ✅ **Decided 2026-12-03: VandyGo**, `vandygo.com` (register it; check `.in` too; trademark search pending) | below |

### D7 name shortlist (decided: VandyGo)

.com availability was checked on 2026-12-03 through a registrar lookup (Shopify domain search). A check is not a hold, so register promptly. The tool could not check `.in`; check that at a registrar before deciding. No trademark search has been done. Search the IP India public register (classes 39 and 42) before spending on branding.

| Name | Meaning / fit | .com on 2026-12-03 |
|---|---|---|
| **VandyGo** | "Vandi" = vehicle in Tamil; local roots, easy for tourists to say | `vandygo.com` available |
| **Gaadiway** | "Gaadi" = vehicle in Hindi; scales nationally beyond Tamil Nadu | `gaadiway.com` available |
| **Saarthi Rentals** | "Saarthi" = charioteer/guide; trust tone | `saarthirentals.com` available |
| **WheelyWay** | Plain English, playful, for tourists | `wheelyway.com` available |
| **Yatrayard** | "Yatra" = journey; marketplace ("yard") feel | `yatrayard.com` available |

Checked and **taken** (.com): vandigo, vandiyo, ridelocal, wheelbay, keyhop, chaavi, rentora, ridekart.

Recommendation: **VandyGo** for a Pondicherry and Tamil Nadu launch, or **Gaadiway** if the national story matters more. Renaming touches the domains (customer, `owners.`, `admin.`, `api.`), the cookie names, the DLT sender ID and the S3 bucket names. All of these are still only in docs and `.env.example`, so a rename now costs nothing.

## Milestone tracker

| Milestone | Status | Started | Completed |
|---|---|---|---|
| Validation (30 days) | ⏳ Not started | | |
| M0 Foundations | 🚧 In progress | 2026-12-03 | |
| M1 Identity & business onboarding | ⏳ Not started | | |
| M2 Fleet, pricing & availability engine | ⏳ Not started | | |
| M3 Search & discovery | ⏳ Not started | | |
| M4 Booking lifecycle | ⏳ Not started | | |
| M5 Admin, notifications & trust | ⏳ Not started | | |
| M6 Operations: pickup/return, payments, reviews | ⏳ Not started | | |
| M7 Pilot hardening & launch | ⏳ Not started | | |

## M0 — Foundations: detail

| Issue | Status | Notes |
|---|---|---|
| VG-001 Monorepo (pnpm + Turborepo, TS strict) | ✅ Done | `apps/{customer,owner,admin,api}`, `packages/{core,contracts,database,notifications,ui,config}`. TypeScript 6.0 (typescript-eslint does not support 7 yet), Next.js 16 |
| VG-002 Lint boundaries + Prettier | ✅ Done | `no-restricted-imports` per folder; verified that a frontend importing `@vandygo/database` and `core` importing `hono` both fail lint |
| VG-003 Local dev setup | ✅ Done | `pnpm dev` runs all apps + 3 API servers; optional `docker compose up db`; console SMS/email adapters |
| VG-004 Migrations | ✅ Code done, ⚠️ **not yet run against a real database** | `0000_extensions`, `0001_foundation` (roles, schema `vg`, all enums, RLS context functions, users, platform_admins, catalog), `0002_reference_seed` (Pondicherry). Runner: checksummed, advisory-locked |
| VG-005 Hono API skeleton | ✅ Done | request id, pino with PII redaction, secure headers, exact-origin CORS, problem+json, `/health` (+ `?deep=1`), `ROUTES=public|admin|jobs`, `withActor()` RLS transaction helper, Vercel entry, cron tick with bearer secret |
| VG-006 Contracts + typed client | ✅ Done | zod route contracts → OpenAPI 3.1 (`pnpm --filter @vandygo/contracts openapi`), typed fetch client with `X-VG-Client` |
| VG-007 Testing infrastructure | ✅ Done (Testcontainers replaced) | Vitest projects `unit` (24 passing) and `integration` (10 tests: migrations, extensions, seed, exclusion constraint, role grants, statement timeout, RLS context isolation, Drizzle drift); integration uses `TEST_DATABASE_URL` (CI service container). Playwright smoke skeleton |
| VG-008 CI | ✅ Written, ⏳ not yet run | `.github/workflows/ci.yml`: format, lint, typecheck, unit, integration (PostGIS 17 service), build; migrate staging on `main` |
| VG-009 Staging infrastructure | ⏳ **Needs you** | Create the Supabase staging project + 6 Vercel projects + domain, per [18 §3](docs/18-deployment-guide.md#3-provisioning-checklist) |
| VG-010 Sentry + uptime | 🟡 Partial | API Sentry wired (enabled by `SENTRY_DSN`). Frontend Sentry SDKs and uptime checks after staging exists |

**M0 exit criteria:** `/health` live on staging ⏳ · CI runs migrations against PostGIS ⏳ (first push) · 3 apps deployed on subdomains ⏳.

