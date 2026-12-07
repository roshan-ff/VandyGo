# 15 — MVP Scope

**MVP goal:** prove that (1) Pondicherry rental shops will keep accurate availability on VandyGo, and (2) customers will book through it. Everything else waits.

**MVP definition of done:** 5 shops live, 50 vehicles listed and kept accurate, 25 completed marketplace bookings, and zero double-bookings.

---

## 1. In scope (MVP)

### Customer app
- [x] Phone OTP registration and login; profile with DOB and licence classes
- [x] City/locality selection (Pondicherry + localities), pickup/return date-time
- [x] Availability search with filters (category, price, transmission, fuel, brand, rating, instant, delivery, distance) and sorts (recommended, price, rating, nearest)
- [x] Compare up to 4 offers
- [x] Shop profiles (info, map, hours, offers, policies, reviews)
- [x] Offer detail with server quote
- [x] Booking: instant and request modes; status tracking; cancellation with policy-based preview
- [x] DL upload with status (owner verifies in person at pickup)
- [x] My bookings dashboard (upcoming, pending, active, past, cancelled)
- [x] Reviews (completed only) and reporting
- [x] Notifications: in-app + SMS + email

### Owner app
- [x] Registration, business profile, **single branch** (data model supports many; UI for adding more is P2)
- [x] Verification documents and submission
- [x] Vehicles (bulk add identical units), photos, documents with expiry dates
- [x] Rate plans with weekend and seasonal rules; live price preview; rental policy templates
- [x] Calendar with blocks (maintenance/manual); reassign unit
- [x] Booking requests: accept/reject with countdown; walk-in/phone bookings
- [x] Pickup and return wizards (basic: odometer, fuel, photos, charges)
- [x] Payment, deposit and refund **recording** (cash/UPI/card at the shop)
- [x] Customer list with notes and block
- [x] Basic analytics (fleet status, bookings, collected, utilisation, response rate)
- [x] Document expiry reminders

### Admin app
- [x] TOTP login
- [x] Verification queue and review with checklist
- [x] Business suspend/reinstate
- [x] Listing moderation
- [x] Bookings monitor and admin cancel
- [x] Customers: search, suspend
- [x] Reports and review moderation
- [x] Catalog management
- [x] Commission plans and ledger (all founding partners on the 0% plan)
- [x] Platform settings and audit log

### Platform
- [x] Exclusion-constraint availability engine, holds and expiry (lazy + job + sweeper)
- [x] RLS tenant isolation, audit logging
- [x] Private document storage with signed URLs
- [x] Sentry, uptime checks, nightly integrity check, backups with a restore drill

## 2. Explicitly postponed

| Feature | Phase | Why it can wait |
|---|---|---|
| Online payments, split settlement, automated refunds | P2 | Pilot shops already take cash/UPI. Adds regulatory and integration work. |
| Rental agreement PDF + e-acceptance | P2 | Shops use paper today. Checkbox in the MVP. |
| WhatsApp Business API notifications | P2 | SMS works. WhatsApp templates need Meta approval. |
| Staff accounts and roles UI | P2 | Pilot shops are owner-operated. The data model supports it. |
| Multi-branch UI | P2 | Few pilot shops have several branches |
| Maintenance module (costs, service history) | P2 | Blocks cover the scheduling need |
| Booking modifications requested by the customer | P2 | Cancel and rebook in the MVP. Owners can extend. |
| Disputes module | P2 | Handled manually by the founder in the pilot |
| Automated DL verification (API) | P2/P3 | In-person check at pickup |
| Commission invoicing automation | P2 | 0% during the pilot |
| Full analytics, "most popular" sort | P2 | Not enough data yet |
| Tamil UI | P2 | English first. Strings externalised. |
| Native mobile apps | P3 | Responsive web + PWA is enough |
| Add-ons (helmets, accessories) | P2 | Free text in the rate plan |
| Delivery distance bands | P2 | Flat fee + radius |
| Sponsored listings | P3, if ever | Fairness first |

## 3. Pre-build checks {#pre-build-checks}

Do these in week 1, in parallel with validation:

1. Domain availability (`vandygo.com` or alternatives) and a trademark search on the IP India public search.
2. DLT registration for SMS (entity, header, OTP template). Takes 1–2 weeks.
3. Confirm the managed PostgreSQL plan supports `postgis` and `btree_gist`.
4. ~~Decide MR-01~~ Decided (D2): permits optional and admin-only. Still confirm with the Puducherry Transport Department and counsel that listing shops without a verified permit is acceptable, and that the `/trust` wording for "✓ Verified" makes no permit claim.
5. Draft the terms of use, privacy notice and owner agreement. Have counsel review them before the pilot launch.

## 4. MVP success and kill criteria (evaluated at month 3 of the pilot)

| Signal | Continue | Rethink |
|---|---|---|
| Shops actively updating availability weekly | ≥ 4 of 5 | ≤ 2 |
| Requests accepted within the SLA | ≥ 80% | < 50% |
| "Not actually available" rejections | < 5% | > 15% |
| Completed marketplace bookings | ≥ 25 | < 10 |
| Customer NPS after rental | ≥ 40 | < 10 |
