# VandyGo

**A multi-vendor vehicle rental marketplace, starting in Pondicherry.**

VandyGo lets independent rental businesses (scooter, bike and car rental shops) list their vehicles in one verified marketplace. Customers search once, compare real availability, prices and deposits across shops, and book. Owners get a full operations dashboard. The platform team gets an admin console to verify businesses, moderate listings and run the marketplace.

> **Status: Planning.** This repository contains the technical implementation plan only. No application code is written until the plan is approved. See [IMPLEMENTATION_STATUS.md](IMPLEMENTATION_STATUS.md).

---

## The three applications

| App | Domain | Who uses it | Purpose |
|---|---|---|---|
| Customer Marketplace | `vandygo.com` | Travellers, residents | Discover, compare and book vehicles |
| Owner Dashboard | `owners.vandygo.com` | Rental business owners and staff | Fleet, pricing, availability, bookings, payments |
| Admin Console | `admin.vandygo.com` | VandyGo platform team | Verification, moderation, disputes, commissions |
| API | `api.vandygo.com` | All three apps | One backend, one database, one set of business rules |

> Domain names are placeholders. Check that `vandygo.com` and the "VandyGo" trademark are available before you spend anything on branding (see [docs/15-mvp-scope.md](docs/15-mvp-scope.md#pre-build-checks)).

## Architecture at a glance

```mermaid
flowchart LR
  C[Customer app<br/>Next.js] --> API
  O[Owner app<br/>Next.js] --> API
  A[Admin app<br/>Next.js] --> API
  API[API<br/>Hono on Vercel] --> DB[(Supabase Postgres<br/>PostGIS · btree_gist)]
  W[Jobs<br/>Vercel Cron + vg.jobs] --> DB
  API --> S3[(Supabase Storage<br/>Mumbai)]
  W --> N[SMS · Email · WhatsApp]
  PG[Payment gateway] -- signed webhooks --> API
```

- **Modular monolith.** One API codebase (deployed to Vercel as `api`, `admin-api` and `jobs`) shares a `packages/core` domain layer, on Supabase Postgres in Mumbai. There are no microservices, no Kafka and no Redis. The reasons are in [docs/03-application-architecture.md](docs/03-application-architecture.md).
- **Double-booking is blocked by the database.** A PostgreSQL exclusion constraint on `tstzrange` periods rejects any overlapping reservation for the same vehicle, however many requests arrive at once. See [docs/12-booking-and-availability-engine.md](docs/12-booking-and-availability-engine.md).
- **Tenant isolation is enforced twice.** Authorisation checks in the application, plus PostgreSQL Row-Level Security underneath them.

## Documentation map

| # | Document | What it answers |
|---|---|---|
| 00 | [Product overview](docs/00-product-overview.md) | What we are building and why |
| 01 | [Business requirements](docs/01-business-requirements.md) | Requirements, rules and **missing requirements we identified** |
| 02 | [Marketplace architecture](docs/02-marketplace-architecture.md) | Actors, trust boundaries, core workflows A–D |
| 03 | [Application architecture](docs/03-application-architecture.md) | Monorepo, stack evaluation, architecture decision records |
| 04 | [Database design](docs/04-database-design.md) | Every table: purpose, keys, indexes, tenancy, retention |
| 05 | [Database schema (SQL)](docs/05-database-schema.sql) | DDL that can be run, including exclusion constraints and RLS |
| 06 | [API specification](docs/06-api-specification.md) | REST endpoints, errors, idempotency |
| 07 | [Authentication & security](docs/07-authentication-and-security.md) | Auth, RBAC, RLS, KYC handling, compliance notes |
| 08 | [Search & ranking](docs/08-marketplace-search-and-ranking.md) | Availability search, PostGIS, fair ranking |
| 09 | [Customer app spec](docs/09-customer-app-specification.md) | Screens and behaviour |
| 10 | [Owner app spec](docs/10-owner-app-specification.md) | Screens and behaviour |
| 11 | [Admin app spec](docs/11-admin-app-specification.md) | Screens and behaviour |
| 12 | [Booking & availability engine](docs/12-booking-and-availability-engine.md) | State machine, transactions, concurrency |
| 13 | [Payments & commission](docs/13-payment-and-commission-system.md) | Money flows, deposits, commission ledger |
| 14 | [UI/UX specification](docs/14-ui-ux-specification.md) | Brand system, components, states |
| 15 | [MVP scope](docs/15-mvp-scope.md) | What ships first, and what waits |
| 16 | [Development roadmap](docs/16-development-roadmap.md) | Milestones and timeline |
| 17 | [Testing strategy](docs/17-testing-strategy.md) | Test plan, including the concurrent double-booking test |
| 18 | [Deployment guide](docs/18-deployment-guide.md) | Environments, CI/CD, backups |
| 19 | [Cost estimation](docs/19-cost-estimation.md) | Monthly infrastructure cost |
| 20 | [Competitive analysis](docs/20-competitive-analysis.md) | Market research with citations |
| 21 | [Customer validation plan](docs/21-customer-validation-plan.md) | 30-day Pondicherry validation |
| 22 | [Future enhancements](docs/22-future-enhancements.md) | Post-MVP backlog |

Supporting material:

- [docs/diagrams/](docs/diagrams/): architecture, ERD and booking lifecycle diagrams (Mermaid)
- [docs/github/milestones.md](docs/github/milestones.md) and [docs/github/issues.md](docs/github/issues.md): GitHub milestone and issue breakdown
- [docs/postman/vandygo.postman_collection.json](docs/postman/vandygo.postman_collection.json): Postman collection
- [.env.example](.env.example): every environment variable the system needs

## Repository layout

```
vandygo/
  apps/
    customer/        Next.js — vandygo.com
    owner/           Next.js — owners.vandygo.com
    admin/           Next.js — admin.vandygo.com
    api/             Hono — api., admin-api. and jobs.vandygo.com (one codebase, ROUTES=public|admin|jobs)
  packages/
    core/            Domain logic: booking engine, pricing, policies (no HTTP, no UI)
    database/        Drizzle schema, migrations, RLS policies, seed data
    contracts/       Zod schemas + generated TypeScript API client
    ui/              Shared shadcn/ui components and design tokens
    notifications/   Templates and channel adapters (SMS, email, WhatsApp)
    config/          Shared TypeScript config (ESLint boundaries live in eslint.config.mjs)
  e2e/               Playwright smoke tests
  docs/
```

## Getting started (development)

Prerequisites: Node.js 22.12+ and pnpm 10 (`npm i -g pnpm`). Docker is optional.

```bash
pnpm install
cp .env.example .env          # then fill in the database URLs (below)
pnpm db:migrate               # applies packages/database/migrations
pnpm dev                      # customer :3000, owner :3001, admin :3002, api :4000, admin-api :4001, jobs :4002
```

**Database.** Use one of:
- **A Supabase dev project** (free tier, region Mumbai). Set `DATABASE_URL_MIGRATOR` to the *direct* connection string (user `postgres`, port 5432) and run `pnpm db:migrate`. Then set passwords for the app roles in the SQL editor (`alter role vandygo_api password '...'`, and the same for `vandygo_admin` and `vandygo_worker`), and point `DATABASE_URL_API/ADMIN/WORKER` at the *transaction pooler* (port 6543, user `vandygo_api.<project-ref>`) with `DATABASE_SSL=true`.
- **Docker:** `docker compose up db`, then use the localhost URLs from `.env.example`.

| Command | What it does |
|---|---|
| `pnpm test` | Unit tests (no database needed) |
| `pnpm test:integration` | Database tests against `TEST_DATABASE_URL`. Use a disposable database: they create roles and run migrations |
| `pnpm lint` / `pnpm typecheck` / `pnpm format:check` | Static checks, including the architecture import boundaries |
| `pnpm build` | Builds all apps and the API bundle |
| `pnpm db:status` | Shows which migrations are applied |
| `pnpm test:e2e` | Playwright smoke tests (`pnpm exec playwright install chromium` first) |

Deployment (Vercel + Supabase) is described in [docs/18-deployment-guide.md](docs/18-deployment-guide.md).

## Defaults

- Timezone: **Asia/Kolkata** for all business logic. Timestamps are stored as `timestamptz` in UTC.
- Currency: **INR**, stored as integer **paise** (`bigint`). Floats are never used for money.
- Languages: English at launch, with Tamil planned (strings are externalised from day one).
