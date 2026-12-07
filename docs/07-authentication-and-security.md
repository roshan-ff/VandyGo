# 07 — Authentication, Security & Compliance

> **Not legal advice.** Statements about Indian law are design inputs drawn from public sources, cited below. Before launch, a qualified advocate and a Chartered Accountant must review the regulatory items marked ⚖️.

---

## 1. Threat model (summary)

| Asset | Main threats | Key controls |
|---|---|---|
| Customer KYC documents | Data leak, owner snooping, insider access | Private bucket, SSE-KMS, booking-window access, 5-min signed URLs, audit of every view |
| Availability and bookings | Double booking, inventory hoarding, fake bookings | Exclusion constraint, short holds, pending cap, phone-verified accounts, rate limits |
| Business identity | Fake shops, stolen photos, scams taking deposits | Manual verification, document checks, platform-wide registration-number uniqueness, shop photos, reports |
| Accounts | OTP abuse/SMS pumping, session theft | OTP rate limits, HttpOnly cookies, audience-bound sessions, admin TOTP |
| Money | Forged payment webhooks, refund fraud | HMAC verification, server-side payment fetch, idempotency, two-person approval for large manual refunds (P2) |
| Admin console | Account takeover → platform-wide access | Separate host, TOTP, allowlist, short sessions, reason-required audit |
| Reviews | Fake reviews, extortion | Completed-booking-only (DB trigger), reports, owner reply |

## 2. Authentication

| App | Primary method | Second factor | Session TTL | Cookie |
|---|---|---|---|---|
| Customer | Phone + SMS OTP (6 digits, 5 min) | — | 30 days sliding | `vg_c` |
| Owner | Phone + SMS OTP; optional email + password | OTP re-confirmation for sensitive actions (bank details, member removal) | 14 days sliding | `vg_o` |
| Admin | Email + password (argon2id) | **TOTP mandatory** | 8 hours absolute | `vg_a` (admin-api host only) |

**Cookies:** `HttpOnly; Secure; SameSite=Lax; Path=/`. Customer and owner cookies are set for `api.vandygo.com`, and the admin cookie only for `admin-api.vandygo.com`. Each cookie holds an opaque random 256-bit token, and the database stores only its SHA-256.

**Audience binding:** a session created through the customer app carries `audience = customer` and is rejected by owner and admin routes. A person who is both a customer and an owner signs in separately to each app. This is deliberate: it keeps privileges contained.

**OTP abuse controls (SMS pumping is a real cost risk):**
- At most 5 OTPs per phone per hour, 10 per IP per hour, and a 30-second resend cooldown.
- Indian numbers (`+91`) only for customer OTP at launch. Foreign customers sign in with email OTP (P2) or an Indian number.
- At most 5 verification attempts per challenge, and the challenge is invalidated after that.
- Cloudflare Turnstile (free) on the OTP request after the first attempt from an IP.
- SMS spend alert in the MSG91 dashboard.

**Indian SMS note:** commercial SMS (including OTPs) must be sent through DLT-registered headers and templates under TRAI rules. Register the entity, header and OTP template with an operator DLT portal **before** launch. Allow 1–2 weeks.

## 3. Authorisation (RBAC)

- **Platform level:** `platform_admins.role` ∈ {`super_admin`, `operations`, `support`, `finance`}. The admin route matrix is in [06 §6](06-api-specification.md#6-admin--httpsadmin-apivandygocomv1admin-audience--admin-mfa-verified).
- **Business level:** `business_members.role` ∈ {`owner`, `manager`, `front_desk`, `mechanic`, `accountant`}, mapped to permissions in code ([06 permission matrix](06-api-specification.md#owner-permission-matrix)). Members can be restricted to branches through `branch_ids`.
- **Customer level:** implicit ownership (`customer_user_id = me`).
- Permission checks live in **one place**: `packages/core/authz`. Route handlers declare `requirePermission('bookings.accept')`. Unit tests cover every role × permission cell.

## 4. Tenant isolation

Described in [04 §5](04-database-design.md#5-tenant-isolation-model): API guards, scoped repositories and PostgreSQL RLS. Test suite T-ISO ([17](17-testing-strategy.md)) attempts cross-tenant access on **every** owner endpoint, generated automatically from the route table.

## 5. Database security

### 5.1 Roles

| Role | Used by | RLS | Privileges |
|---|---|---|---|
| `postgres` (Supabase owner) | CI/CD migrations only, direct connection | owner | DDL. Never used by the running app. |
| `vandygo_api` | api.vandygo.com | **enforced** | SELECT/INSERT/UPDATE; no DELETE; no UPDATE on `audit_logs`; read-only catalog |
| `vandygo_admin` | admin-api host | enforced, plus explicit `platform_full` policies | As api, plus admin tables. Every write is audited by the app. |
| `vandygo_worker` | jobs (cron) | enforced, plus explicit `platform_full` policies | As needed by jobs |

All three app roles are `NOBYPASSRLS`, with per-role `statement_timeout` and `idle_in_transaction_session_timeout` (migration 0001).

### 5.2 Transaction context

Every API transaction begins with `set_config('app.user_id', …, true)` and `set_config('app.business_ids', …, true)`. The `true` (local) flag means the values disappear at commit, so pooled connections never leak context between requests.

### 5.3 Scoped elevation for customer commands

Creating or cancelling a booking writes tenant rows (occupancy, charges) on behalf of a customer. `core.withBusinessScope(businessId, reason, fn)`:
1. verifies the business is `approved` (or that the booking belongs to the customer, for a cancellation);
2. sets `app.business_ids` to **only** that business for the duration of `fn`;
3. is callable only from the command handlers `booking.create` and `booking.customerCancel` (enforced by an ESLint rule and a code-owner review);
4. writes an audit entry.

### 5.4 Other

- TLS to the database (`sslmode=verify-full`); apps connect through the Supabase pooler with per-role passwords; the Supabase Data API is disabled; Supabase network restrictions can limit direct connections to CI and admin IPs.
- Managed PostgreSQL encryption at rest.
- Secrets are kept in the hosting secret stores. `AUTH_SECRET`, `QUOTE_SIGNING_SECRET` and the TOTP envelope key are rotated yearly.

## 6. KYC and sensitive document handling

**Data minimisation:**
- The primary document is the **driving licence** (front and back), because rental legally depends on it. Foreign nationals use a passport and an IDP.
- **Do not collect Aadhaar numbers or full Aadhaar copies.** If an owner insists on a second ID, accept a *masked* Aadhaar (first 8 digits hidden) or another ID. ⚖️ Confirm with counsel. Aadhaar has specific legal restrictions on collection and storage by private entities.
- Store the **masked** licence number in the database. The image lives only in object storage.

**Storage:**
- Private bucket `vandygo-private-*` with Block Public Access on, SSE-KMS (customer-managed key), versioning on, and lifecycle rules that implement retention.
- Object keys are random: `kyc/{userId}/{uuid}.jpg`. They contain no names or phone numbers.
- Uploads use a **Supabase Storage signed upload URL** limited to one key, content type and maximum size (10 MB), valid for 5 minutes. After upload the API verifies the object's size, its type (magic bytes) and its SHA-256, then strips EXIF data from images in a background job.

**Access:**
- Customers: their own documents, any time.
- Owners and staff with `customers.kyc.view`: only through `owner_get_customer_document()`, which enforces the booking window (pending → 30 days after the end). The API returns a **5-minute presigned GET**. Every call is audit-logged as `kyc.document.view`, and the customer can see an access log ("Sea Breeze Rentals viewed your licence on 15 Jan").
- Admins: only with a recorded reason. Audited.
- Watermark (P2): document views in the owner app are rendered with a "Viewed by {business} for {booking code}" overlay to discourage reuse.

## 7. Application security checklist

| Area | Control |
|---|---|
| Input validation | Zod on every request body, query and parameter. Unknown fields are rejected (`.strict()`). |
| Output encoding | React escapes by default. User-generated markdown (policies) is sanitised with an allowlist. |
| SQL injection | Drizzle-parameterised queries only. Raw SQL is reviewed and uses parameters. |
| Security headers | CSP (nonce-based scripts) on all Next apps, `frame-ancestors 'none'` on owner and admin, HSTS preload, `X-Content-Type-Options`, `Referrer-Policy: strict-origin-when-cross-origin`, `Permissions-Policy` |
| CORS | Exact-origin allowlist per host. Credentials only for those origins. |
| Rate limiting | Cloudflare WAF rate rules (edge) plus in-app token buckets: public 120/min/IP, auth 10/min/IP, writes 30/min/user |
| Uploads | Presigned, size-limited and type-checked. Images re-encoded to WebP in a background job (removes payloads and EXIF). |
| Dependencies | Renovate, `pnpm audit` in CI, GitHub secret scanning, CodeQL |
| Logging | pino structured logs. **PII redaction** paths for phone, email, name, address, document keys and tokens. Request id propagated. |
| Errors | No stack traces to clients. Sentry with PII scrubbing. |
| Admin | Separate host, TOTP, optional IP allowlist, 8 h sessions, reason-required audit, no bulk export without the `super_admin` role |
| Backups | Supabase daily backups (7 days), plus a nightly encrypted `pg_dump` off-site (30-day retention), plus a **monthly restore drill** |

## 8. Payment webhook security

1. Read the **raw body** before JSON parsing and verify the HMAC with a constant-time comparison.
2. Reject if the timestamp skew is over 5 minutes (where the gateway provides a timestamp).
3. Insert into `gateway_events` with unique `(gateway, event_id)`; duplicates are ignored.
4. Respond `200` quickly. Processing happens in a job.
5. The job **re-fetches** the payment by id from the gateway API and checks the amount, currency and order id against our records before changing any booking.
6. Every state change is idempotent, keyed on `gateway_payment_id`.

## 9. Fraud and abuse controls

| Risk | Control |
|---|---|
| Fake business taking deposits | Manual verification. Shop photos with signboard. Rental permit and RC checks. Customers pay the deposit at pickup in person (MVP). "Report this shop" link. |
| Duplicate/stolen vehicle listings | Registration number unique platform-wide. Image perceptual hash duplicate check (P2). |
| Inventory hoarding by fake customers | Phone OTP, 3 pending requests maximum, cancellation-rate tracking, admin suspension |
| Owner rejects then re-offers at a higher price via WhatsApp | Rejection reasons tracked. Rejection rate shown to the admin and fed into ranking. |
| Review manipulation | Completed bookings only. One per booking. Pattern alerts (many 5★ from new accounts at one shop). |
| SMS pumping | §2 controls |

## 10. Indian regulatory considerations ⚖️

| Topic | What we know | Design response | Status |
|---|---|---|---|
| **Digital Personal Data Protection Act, 2023 + DPDP Rules, 2025** | Rules notified 13/14 Nov 2025 with phased commencement. Most Data Fiduciary obligations (notice, consent, security safeguards, breach intimation, retention/erasure, grievance redressal) apply from **13 May 2027** per reported timelines.[^dpdp1][^dpdp2] | Build compliant from day one: itemised privacy notice, purpose-specific consent records, retention schedule ([04 §6](04-database-design.md#6-data-retention-schedule)), erasure flow, breach response runbook, a grievance officer contact in-app, and data processor agreements with vendors (SMS, email, storage, gateway). | Confirm the exact applicability and dates with counsel |
| **Self-drive rental licensing** | Rent a Motor Cycle Scheme, 1997 and Rent a Cab Scheme, 1989 govern self-drive rentals, with state-granted licences and commercial registration.[^rams] | Permit evidence is **optional** (decision D2). Permit status and per-vehicle `registration_type` are admin-only, for internal risk tracking. Customer-facing copy and marketing must not claim shops are permitted or compliant. | Validate local practice with the Puducherry Transport Department |
| **Payment aggregation** | Platforms that collect funds on behalf of merchants are regulated by the RBI's payment aggregator framework. | **VandyGo never holds customer funds.** Use a licensed PA's split product (Razorpay Route / Cashfree Easy Split) in P2. Owners collect deposits directly in the MVP. | Confirm the structure with the gateway's compliance team |
| **GST on commission / e-commerce rules** | Platform services are taxable. E-commerce operator TCS (GST s.52) and income-tax TDS (s.194-O) may apply once VandyGo facilitates payments. | GSTIN field, commission invoices with tax, ledger fields for TCS/TDS. | Confirm with a CA before P2 payments |
| **Consumer Protection (E-Commerce) Rules, 2020** | Marketplace e-commerce entities have disclosure and grievance duties (seller details, grievance officer, return/refund and cancellation information). | Seller details on every listing, a grievance officer page, cancellation policy shown before booking, complaint handling SLAs. | Confirm with counsel |
| **IT Act intermediary obligations** | Possible intermediary due diligence (terms, takedown, grievance). | Terms of use, content reporting, takedown workflow in the admin. | Confirm with counsel |
| **SMS (TRAI DLT)** | Commercial SMS needs DLT registration. | Register before launch. | Required |

## 11. Incident response (lean)

1. Detect: Sentry alerts, uptime alerts, the integrity check job, and user reports.
2. Contain: feature flags (`bookings.enabled`, `kyc.owner_access.enabled`), revoke sessions, rotate keys.
3. Assess whether personal data is involved. If so, follow the DPDP breach intimation obligations (to the Board and affected users) within the prescribed timelines once applicable. Prepare a template in advance.
4. Write a post-incident note in `docs/incidents/` within 5 days.

[^dpdp1]: PIB, DPDP Rules notification document (Nov 2025): <https://static.pib.gov.in/WriteReadData/specificdocs/documents/2025/nov/doc20251117695301.pdf>
[^dpdp2]: Taxmann analysis of the DPDP Act and Rules timeline: <https://www.taxmann.com/post/blog/analysis-indias-dpdp-act-and-rules/>; YourStory, "rollout stretched over 18 months": <https://yourstory.com/2025/11/digital-personal-data-protection-dpdp-rules-2025-rollout-over-18-months>
[^rams]: Rent a Motor Cycle Scheme, 1997: <https://www.aptransport.org/html/pdf/the_rent_a_motor_cycle_scheme_1997.pdf>; Rent a Cab Scheme, 1989: <https://www.aptransport.org/html/pdf/rent_a_cab_scheme_1989.pdf>
