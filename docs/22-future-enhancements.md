# 22 — Future Enhancements

The backlog after MVP and Phase 2 (see [16](16-development-roadmap.md)). Prioritise each item with evidence from pilot data, not intuition.

---

## Marketplace and customer

| Enhancement | Value | Dependencies |
|---|---|---|
| Online prepayment with split settlement + automated refunds | Fewer no-shows, automatic commission | PA product, CA sign-off (P2) |
| Deposit pre-authorisation / gateway-held deposits | Customer trust; no cash handling | Gateway capability + regulatory check |
| Delivery distance bands and hotel delivery scheduling | Higher-value bookings | Branch delivery zones |
| Add-ons (extra helmet, phone mount, child seat, luggage carrier) | ARPU | `addons` table + quote lines |
| Multi-day itineraries and one-way rentals (Pondicherry → Chennai) | New use cases | Cross-branch returns, fees |
| Long-term / monthly rentals for residents and students | Steady demand off-season | Monthly pricing (exists), recurring payment |
| Saved KYC with automated DL verification | Faster checkout | Licensed verification provider / DigiLocker integration |
| Reviews with photos; Q&A on listings | Trust | Moderation load |
| Tamil, Hindi, French UI (French for Pondicherry tourism) | Reach | i18n (ready) |
| Loyalty / referral credits | Retention | Funded by the platform, not owners |
| Native apps | Push and retention | Only if PWA metrics show the need |

## Owner

| Enhancement | Value |
|---|---|
| WhatsApp bot for owners: accept or reject requests by replying "1"/"2" | Faster response without opening the app |
| Dynamic pricing suggestions from demand (zero-result searches, occupancy) | Revenue |
| GPS/telematics integration for odometer and location | Fraud and damage reduction |
| Damage photo comparison (pickup vs return) with AI assistance | Faster, fairer settlements |
| Accounting export (Tally, Zoho Books), GST invoices for customers | Back-office time |
| Staff performance and shift reports | Multi-branch operators |
| Channel manager: sync with other aggregators' calendars | Single source of availability |
| Fleet financing / insurance partner offers | Owner value; potential revenue share |

## Platform and admin

| Enhancement | Value |
|---|---|
| Automated fraud scoring (new account + high value + far location) | Risk |
| Image perceptual hashing to detect reused photos | Fake listings |
| Dispute resolution SLA tracking and templates | Operations |
| City launch toolkit: seed localities, landing pages, onboarding playbook | Expansion speed |
| Read replica + materialised search index | Scale |
| Partition `vehicle_occupancies` and `bookings` by city or time | Scale |
| Data warehouse (e.g. nightly export to DuckDB/BigQuery) for analytics | Insight without loading the primary database |
| Public partner API (hotels, travel agents) | Distribution |
| Sponsored placement (labelled, capped, filter-respecting) | Revenue, only if the fairness rules hold |

## Expansion

1. Choose the next cities using VandyGo's own demand data and the same validation playbook. Candidates: tourist towns with fragmented two-wheeler rental supply (e.g. coastal Tamil Nadu and Kerala, hill stations).
2. Per-city: the regulatory check (state rules under the rental schemes), the locality seed, and in-person owner onboarding.
3. Per-city ranking calibration (the distance decay constant differs between a compact town and a sprawling metro).
