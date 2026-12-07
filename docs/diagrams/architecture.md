# Architecture Diagrams

## 1. System context

```mermaid
flowchart TB
  cust([Customer]) --> CA[Customer app · vandygo.com]
  own([Owner / Staff]) --> OA[Owner app · owners.vandygo.com]
  adm([Platform admin]) --> AA[Admin app · admin.vandygo.com]

  CA --> API[api.vandygo.com]
  OA --> API
  AA --> AAPI[admin-api.vandygo.com]

  API --> DB[(Supabase Postgres · Mumbai · PostGIS · btree_gist)]
  AAPI --> DB
  WK[Jobs · Vercel Cron + vg.jobs] --> DB
  API --> S3[(Supabase Storage · Mumbai)]
  AAPI --> S3
  WK --> S3
  WK --> SMS[MSG91 SMS]
  WK --> EMAIL[Amazon SES]
  WK -.P2.-> WA[WhatsApp Cloud API]
  GW[Payment gateway · P2] -. webhook .-> API
  API -.P2.-> GW
```

## 2. Container / deployment view

```mermaid
flowchart LR
  subgraph Vercel [Vercel · bom1]
    C[customer Next.js]
    O[owner Next.js]
    A[admin Next.js]
    API1[api · ROUTES=public · role vandygo_api]
    API2[admin-api · ROUTES=admin · role vandygo_admin]
    JOBS[jobs · ROUTES=jobs · role vandygo_worker]
    CRON((Vercel Cron · 1 min)) --> JOBS
  end
  subgraph Supabase [Supabase · ap-south-1]
    POOL[Supavisor · transaction pooler]
    PG[(Postgres · PostGIS · pg_cron)]
    ST[(Storage)]
    POOL --> PG
  end
  C & O --> API1
  A --> API2
  API1 & API2 & JOBS --> POOL
  API1 & API2 & JOBS --> ST
```

## 3. Code module view (monorepo)

```mermaid
flowchart TB
  subgraph apps
    customer & owner & admin
    api
  end
  subgraph packages
    contracts[contracts · zod + client]
    ui[ui · shadcn + tokens]
    core[core · domain services]
    database[database · drizzle + SQL + RLS]
    notifications
  end
  customer --> contracts & ui
  owner --> contracts & ui
  admin --> contracts & ui
  api --> core & contracts & database & notifications
  core --> database
```

## 4. Request pipeline (API)

```mermaid
flowchart LR
  R[Request] --> RID[requestId + log] --> CORS --> RL[rate limit] --> S[session → actor]
  S --> AUD[audience guard] --> TEN[tenant + permission guard] --> V[zod validate]
  V --> IDEM[idempotency] --> H[handler → core service]
  H --> TX[(db.transaction · SET LOCAL app.* · domain writes · enqueue jobs)]
  TX --> E[error mapper → problem+json]
```
