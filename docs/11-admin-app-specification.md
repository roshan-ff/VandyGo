# 11 — Admin App Specification (`admin.vandygo.com`)

An internal tool for the VandyGo team, desktop-only, and dense by design. It talks **only** to `admin-api.vandygo.com`. Every mutating action asks for a reason and writes an audit log.

---

## 1. Access

- Email + password + **TOTP** (mandatory at first login). The session lasts 8 hours with no "remember me".
- Optional IP allowlist (`ADMIN_IP_ALLOWLIST`).
- Roles: `super_admin`, `operations`, `support`, `finance`. The navigation hides sections the role cannot use, and the API enforces the same rules.
- The pilot has one admin (the founder) with `super_admin`. Roles exist from day one so that adding help later is safe.

## 2. Navigation

| Section | Purpose | MVP |
|---|---|---|
| Overview | Marketplace KPIs and queues | M |
| Verification queue | Business applications | M |
| Businesses | All businesses, suspend/reinstate, commission plan | M |
| Listings moderation | New vehicles, photos | M |
| Bookings | Monitor all bookings, intervene | M |
| Customers | Accounts, suspension | M |
| Reports & reviews | Moderation queue | M |
| Disputes | Threaded cases | P2 (MVP: notes on booking) |
| Catalog | Cities, localities, categories, brands, models | M |
| Commissions & invoices | Ledger, statements | M (ledger), P2 (invoices) |
| Analytics | Platform metrics | P2 (MVP: overview tiles) |
| Settings | Platform settings, ranking weights | M |
| Audit log | Search all audit events | M |

## 3. Overview

Tiles: businesses (total / approved / pending review / suspended), listed vehicles, bookings (pending / confirmed / active / completed / cancelled for today, 7d and 30d), GBV and completed booking value (30d), platform commission accrued, and the median owner response time.

Queues with counts and the oldest item's age: verification applications, listings to moderate, open reports, open disputes, and expiring vehicle documents across the platform.

Alerts: integrity check failures, businesses with response rate below 50%, spikes in cancellations.

## 4. Business verification

**Queue:** submitted applications sorted oldest first, with a target SLA of 1 business day.

**Review screen (split view):**
- Left: business details, branches on a map, owner identity, vehicles (with RC/insurance), rate plans and policies (sanity check for misleading prices).
- Right: a document viewer (signed URLs, rendered in-browser, no download by default) and a **checklist**:

| Check | Pass criteria |
|---|---|
| Owner identity | Name matches the business owner. Document legible, not expired. |
| Business proof | Matches the legal name and address |
| Rental permission (optional, D2) | If uploaded: valid permit for the self-drive category, name matches. Approve sets `rental_permit_status = verified` and `valid_until`. Not uploading never blocks approval. Permit info is admin-only: the business list has a permit-status column and filter, plus a "no verified permit" report (BR-73). |
| Location | Pin matches the address. Shop photos show signage. |
| Vehicles | RC matches the registration number and model. Insurance valid. Registration type recorded (commercial / private / unknown); admin-only, not a blocker. |
| Prices & policies | No misleading terms. Deposit reasonable for the category. |
| Duplicate check | No match of phone, GSTIN, registration numbers or photos with other businesses |
| Phone verification call | Admin called the business number (recommended for the pilot) |

Decisions: **Approve**, **Request changes** (per-item notes go to the owner), **Reject** (reason). Each decision creates a `business_verification_reviews` row.

## 5. Businesses

Searchable table: name, city, status, vehicles, bookings (30d), rating, response rate, cancellation rate, commission plan. Detail page tabs: Profile, Branches, Vehicles, Bookings, Reviews, Documents, Commission, Members, Audit.

Actions: suspend (reason, plus the choice "honour existing bookings" vs "cancel and notify"), reinstate, change the commission plan (effective date), and force re-verification.

## 6. Listings moderation

New vehicles and photos from approved businesses (when `require_vehicle_review` is on; default **on** during the pilot). The queue shows photos, model and price. Actions: approve, reject with reason, or edit the model mapping. Bulk approve is allowed for identical units.

## 7. Bookings monitor

Filters: status, city, business, channel, date range, "pending older than SLA", "overdue returns". Detail: the full timeline, both parties, charges and payments, notes. Admin actions: cancel (reason; triggers refund rules), add an internal note, open a dispute. Admins **cannot** edit prices or periods directly. Changes go through the owner or a dispute, which keeps responsibility clear.

## 8. Customers

Search by phone, name or booking code. Detail: profile, KYC status, bookings, reports filed and received, notes. Actions: suspend/reinstate (reason), and view documents (reason required; audited).

## 9. Reports, reviews and disputes

- **Reports queue:** target preview, reason and reporter. Actions: dismiss, hide review, remove review, suspend listing or business.
- **Reviews:** search, and a pattern view (many reviews from new accounts at one business).
- **Disputes (P2):** category, amount, a thread with the customer and business (internal notes hidden from both), evidence (inspection photos side by side), outcome (in favour of customer / business / split, plus the agreed refund recorded). The MVP handles disputes over phone/WhatsApp, with notes on the booking.

## 10. Catalog

CRUD for cities (with a "go live" toggle), localities (pin plus optional polygon drawing), categories (minimum age, licence classes), brands and models (fuel, transmission, seats, cc, default image), plus a queue of owner "add model" requests.

## 11. Commissions and invoices

- Commission plans: name, model (free / commission / subscription / hybrid), rate (bps), min/max per booking, monthly fee, channels.
- Per-business assignment with effective dates (non-overlapping, enforced by the database).
- Ledger: completed marketplace bookings with base amount, rate, commission, tax and status. Filters by business and month. Export CSV.
- Invoices (P2 automated; the MVP generates a monthly statement PDF manually): generate → issue → mark paid (UPI reference) → overdue reminders. Businesses overdue by more than 30 days can be auto-hidden from search (setting).

## 12. Settings and audit

- Platform settings (key/value with descriptions): booking limits, SLAs, review window, ranking weights, feature flags. Every change records a reason.
- Audit log: filter by actor, action, entity and date. Read-only. Export restricted to super_admin.
