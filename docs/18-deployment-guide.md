# 18 — Deployment Guide (Vercel + Supabase)

Hosting decision D6 / ADR-0012: **Vercel** runs the three frontends and the API as serverless functions. **Supabase** provides Postgres and file storage. Both are in Mumbai.

## 1. Environments

| Env | Purpose | Data | Hosting | URL pattern |
|---|---|---|---|---|
| local | Development | Seed fixtures | `pnpm dev` on your machine, connected to the **dev** Supabase project (or a local Postgres if Docker is installed) | `localhost:3000/3001/3002/4000` |
| preview | Every pull request | Dev project | Vercel preview deployments | `*.vercel.app` |
| staging | Integration, pilot demos, E2E | Synthetic + anonymised | Supabase project `vandygo-staging` + Vercel projects (staging env) | `*.staging.vandygo.com` (Vercel deployment protection on) |
| production | Live | Real | Supabase project `vandygo-prod` + Vercel production | `vandygo.com`, `owners.`, `admin.`, `api.`, `admin-api.`, `jobs.` |

## 2. Production topology

```mermaid
flowchart TB
  U[Users] --> V
  subgraph V [Vercel · region bom1]
    C[customer · Next.js]
    O[owner · Next.js]
    A[admin · Next.js]
    API[api · Hono · ROUTES=public<br/>role vandygo_api]
    AAPI[admin-api · Hono · ROUTES=admin<br/>role vandygo_admin]
    J[jobs · Hono · ROUTES=jobs<br/>role vandygo_worker]
    CRON((Vercel Cron<br/>every minute)) --> J
  end
  subgraph S [Supabase · ap-south-1 Mumbai]
    POOL[Supavisor pooler :6543]
    PG[(Postgres · PostGIS · btree_gist · pg_cron)]
    ST[(Storage · vg-public · vg-private)]
    POOL --> PG
    PGC((pg_cron · SQL sweeps)) --> PG
  end
  C & O --> API
  A --> AAPI
  API & AAPI & J --> POOL
  API & AAPI & J --> ST
  J --> MSG[MSG91 SMS]
  J --> SES[Amazon SES]
  GH[GitHub Actions] -->|migrations · nightly pg_dump| PG
```

- Every Vercel project uses function region **`bom1`** so it sits next to the Supabase Mumbai database.
- `apps/api` is deployed **three times**, set by the `ROUTES` env var. Each deployment has its own hostname and its own database role:
  - **`api`** (`ROUTES=public`): public, `/me`, owner and webhook routes.
  - **`admin-api`** (`ROUTES=admin`): admin routes only.
  - **`jobs`** (`ROUTES=jobs`): `/internal/cron/*`, protected by `CRON_SECRET`. Vercel sends it as `Authorization: Bearer`.
- The frontends hold **no** database or Supabase credentials. They talk only to the API.

## 3. Provisioning checklist

### 3.1 Supabase (per environment: dev, staging, prod)

1. Create the project in region **South Asia (Mumbai) `ap-south-1`**. Choose a strong DB password and keep it in your password manager.
2. **Settings → API → disable the Data API**, or at least make sure schema `vg` is never added to the exposed schemas.
3. **Database → Extensions:** confirm `postgis`, `btree_gist`, `citext`, `pgcrypto` and `pg_cron` are available. Migration `0000_extensions.sql` enables them, and `SELECT * FROM pg_available_extensions` lists what can be installed.
4. Run migrations from your machine or CI using the **direct/session** connection string (`DATABASE_URL_MIGRATOR`). Migrations run as the project owner `postgres`. Migration `0001` creates the roles `vandygo_api`, `vandygo_admin` and `vandygo_worker`. Set each role's password with `ALTER ROLE ... PASSWORD` from the SQL editor. Passwords never go into a migration.
5. Build runtime connection strings with the **transaction pooler** (port 6543): `postgres://vandygo_api.<project-ref>:<password>@aws-0-ap-south-1.pooler.supabase.com:6543/postgres`. Copy the exact host from the Supabase dashboard's Connect panel.
6. **Storage:** create buckets `vg-public` (public, 8 MB limit, image MIME types) and `vg-private` (private, 10 MB limit). Migration `0002` can do this through `storage.buckets` if preferred.
7. Copy the **service-role key** into the API projects' env vars only (`SUPABASE_SERVICE_ROLE_KEY`). Never put it in a frontend project or a `NEXT_PUBLIC_*` variable.
8. Production only: Supabase **Pro** plan (daily backups, no auto-pause), network restrictions if needed, and an enabled spend cap.

### 3.2 Vercel

1. One team on the **Pro** plan for staging and production. Hobby is non-commercial only and limits crons to daily runs, so per-minute job drains are impossible on it.
2. Create **six projects** from the same Git repo:

| Project | Root directory | Key env | Domain (prod) |
|---|---|---|---|
| `vandygo-customer` | `apps/customer` | `NEXT_PUBLIC_API_URL` | `vandygo.com` |
| `vandygo-owner` | `apps/owner` | `NEXT_PUBLIC_API_URL` | `owners.vandygo.com` |
| `vandygo-admin` | `apps/admin` | `NEXT_PUBLIC_ADMIN_API_URL` | `admin.vandygo.com` |
| `vandygo-api` | `apps/api` | `ROUTES=public`, `DATABASE_URL_API` | `api.vandygo.com` |
| `vandygo-admin-api` | `apps/api` | `ROUTES=admin`, `DATABASE_URL_ADMIN` | `admin-api.vandygo.com` |
| `vandygo-jobs` | `apps/api` | `ROUTES=jobs`, `DATABASE_URL_WORKER`, `CRON_SECRET` | `jobs.vandygo.com` |

3. Set every project's **Functions region to `bom1`** (in `vercel.json` or the project settings).
4. Use Vercel's ignored-build-step (`npx turbo-ignore`) so a project rebuilds only when its code or dependencies change.
5. Cron is configured in `apps/api/vercel.json` and only acts when `ROUTES=jobs`. The other two API projects ignore the endpoint and return 404.
6. Turn on **Deployment Protection** for staging and previews, and Vercel Firewall rate-limit rules for `/v1/auth/*` and `/v1/public/search`.

### 3.3 Other services

- **DNS:** point the domain at Vercel. Cloudflare in DNS-only mode is optional. Don't proxy Vercel through Cloudflare.
- **MSG91:** DLT entity, header and templates registered, plus the sender ID and OTP template ID.
- **Amazon SES (ap-south-1):** used for email only. Verify the domain (DKIM, SPF, DMARC), request production access, and create an IAM user limited to `ses:SendEmail`.
- **Sentry:** projects for customer, owner, admin and api (one project with the `ROUTES` tag), with PII scrubbing on.
- **Uptime:** Better Stack or UptimeRobot (free) on `/health` for api and admin-api, the three homepages, and a "last tick" heartbeat for jobs.

## 4. CI/CD (GitHub Actions + Vercel Git integration)

```
on: pull_request
  └─ install (pnpm, cache) → lint → typecheck → unit
     → integration (service container postgis/postgis, migrations applied)
     → build (turbo, affected only)
  Vercel: preview deployments for the affected projects (automatic)

on: push to main
  └─ all PR checks
     → migrate staging   (DATABASE_URL_MIGRATOR from GitHub Environment "staging")
     → Vercel deploys staging automatically (main → staging env alias)
     → smoke tests against staging (/health, search, quote)

on: tag v*
  └─ manual approval (GitHub Environment "production")
     → migrate production
     → promote the matching Vercel deployments to production
     → post-deploy smoke
```

**Migrations** must be backwards-compatible (expand → migrate → contract), because Vercel switches traffic to new functions while old ones may still be running. A migration runs **before** the deploy is promoted, and a failed migration stops the release.

**Rollback:** use Vercel's instant rollback to the previous deployment. Because every migration is expand-only, the old code keeps working against the new schema.

## 5. Configuration and secrets

- All variables are listed in [/.env.example](../.env.example).
- Secrets live in **Vercel encrypted env vars**, scoped per environment, and in **GitHub Environments** for CI migrations. They never go in the repo.
- Frontend projects receive only `NEXT_PUBLIC_*` values and their Sentry DSN.
- Rotation: DB role passwords and the Supabase service key every 6 months. `AUTH_SECRET`, `QUOTE_SIGNING_SECRET` and `CRON_SECRET` yearly, with dual-key verification during rotation.

## 6. Backups and recovery

| Layer | Mechanism | Retention | Test |
|---|---|---|---|
| Postgres | Supabase daily backups (Pro) | 7 days | **Monthly restore drill**: restore into a scratch project and run the integrity check |
| Postgres (off-site) | Nightly GitHub Actions job: `pg_dump -Fc` via the session pooler → encrypted with `age` → uploaded to off-site storage (a separate provider or account) | 30 days | Quarterly restore |
| Storage `vg-private` | Keys are never overwritten (new key per upload); weekly sync to the off-site location | Per the retention schedule | Restore one object quarterly |

**RPO** ≈ 24 h at pilot (daily backups; buy the PITR add-on before scaling). **RTO** ≤ 4 h, following the restore runbook.

## 7. Runbooks (to write in M7)

`docs/runbooks/`:
- deploy and rollback
- restore the database
- rotate secrets
- revoke all sessions
- disable bookings (feature flag)
- SMS provider down: switch to email + in-app and extend owner SLAs automatically
- suspected data breach
- integrity check failure: a double occupancy found should be impossible, so investigate immediately
- the jobs heartbeat is stale

## 8. Monitoring and alerts

| Signal | Threshold | Action |
|---|---|---|
| API 5xx rate | > 1% over 5 min | Page |
| Search p95 | > 800 ms over 15 min | Investigate (Supabase query performance report) |
| Oldest due job in `vg.jobs` | > 5 min | Check the Vercel Cron logs and the `jobs` project |
| Jobs heartbeat (`/internal/cron/tick` last success) | > 3 min old | Page |
| Holds past expiry not released | > 0 for more than 5 min | Check `cron.job_run_details` (pg_cron) |
| Integrity check | Any violation | Page |
| SMS failures | > 10% in 15 min | Switch channel / check provider status |
| Supabase pooler connections / DB CPU / disk | > 80% | Raise compute size |
