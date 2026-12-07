# 01 — Business Requirements

This document turns the product brief into numbered, testable requirements. It also lists the **missing requirements** found while designing the system. Requirement IDs (`BR-xx`) are referenced from the specs, tests and GitHub issues.

Priority key: **M** = MVP, **P2** = Phase 2 (after pilot), **P3** = later.

---

## 1. Actors

| Actor | Authenticates in | Scope of access |
|---|---|---|
| Guest | Customer app | Public, approved listings only |
| Customer | Customer app | Own profile, own bookings, own KYC documents |
| Business Owner | Owner app | Everything within businesses they own |
| Business Staff | Owner app | Their business, limited by role and branch |
| Platform Admin | Admin app | Platform-wide, limited by admin role, always audited |
| System (worker) | n/a | Scheduled jobs: expiry, reminders, aggregation |

## 2. Functional requirements

### 2.1 Customer

| ID | Requirement | Pri |
|---|---|---|
| BR-01 | Customers register and sign in with a mobile number and OTP. Passwords are not required. | M |
| BR-02 | Customers maintain a profile with name, email (optional), date of birth and emergency contact. | M |
| BR-03 | Customers search by city or locality, pickup date-time, return date-time and vehicle category. | M |
| BR-04 | Filters cover category, price range, transmission, fuel type, brand, minimum rating, distance and instant-bookable. | M |
| BR-05 | Sorting by recommended, lowest price, highest rating and nearest. "Most popular" is P2. | M |
| BR-06 | Search results show **only** vehicles that are free for the whole requested period. | M |
| BR-07 | A result card shows photos, brand/model, category, total price for the period, per-day price, deposit, fuel, transmission, seats, shop name, rating, pickup locality and distance. | M |
| BR-08 | Customers compare up to 4 options side by side (see field list in [09](09-customer-app-specification.md#compare)). | M |
| BR-09 | Each business has a public profile: logo, photos, address, map, hours, verification badge, rating, vehicles, policies and reviews. | M |
| BR-10 | Customers receive a server-calculated quote with rental, delivery and deposit, plus the extra-km, late-return and cancellation terms. | M |
| BR-11 | Customers submit a booking. It is either confirmed instantly (instant-book shops) or sent to the owner for approval. | M |
| BR-12 | Customers track booking status and receive notifications on every change. | M |
| BR-13 | Customers cancel according to the cancellation policy snapshot taken at booking time. | M |
| BR-14 | Customers request a booking modification (dates or vehicle) and the owner approves it. | P2 |
| BR-15 | Customers upload driving licence (front/back) and see verification status. | M |
| BR-16 | The dashboard groups bookings as upcoming, pending, active, completed and cancelled. | M |
| BR-17 | Only customers with a completed booking can review that business, once per booking. | M |
| BR-18 | Customers and owners can report a review as inappropriate. | M |
| BR-19 | Customers view and download their rental agreement PDF. | P2 |
| BR-20 | Customers pay an advance online, and refunds are tracked. | P2 |

### 2.2 Owner

| ID | Requirement | Pri |
|---|---|---|
| BR-30 | Owners register and create a business profile (legal name, display name, type, GSTIN optional, contact). | M |
| BR-31 | A business has 1..n branches, each with address, geo-location, contact, hours and pickup/return rules. | M (multi-branch UI: P2) |
| BR-32 | Owners upload verification documents (see §4) and submit the business for review. | M |
| BR-33 | Owners add, edit and archive vehicles (units) with registration number, model, year, fuel, transmission, photos, documents and expiry dates. | M |
| BR-34 | Owners define rate plans (hourly, daily, weekly, weekend, seasonal; deposit, included km, extra-km, late fee) and assign them to vehicles. | M |
| BR-35 | Owners see a calendar of each vehicle and block periods for maintenance or other reasons. | M |
| BR-36 | The system makes it **impossible** to create two overlapping reservations or blocks on one vehicle. | M |
| BR-37 | Owners accept or reject booking requests before the response deadline. | M |
| BR-38 | Owners create walk-in and phone bookings in the same calendar. | M |
| BR-39 | Owners record pickup (identity checked, odometer, fuel, photos) and return (odometer, fuel, damage, extra charges). | M (basic) |
| BR-40 | Owners record payments received (cash, UPI, card) and deposit refunds. | M |
| BR-41 | Owners view a customer's KYC status, and documents only for bookings with their business. | M |
| BR-42 | Owners invite staff and assign roles: owner, manager, front desk. | P2 |
| BR-43 | Maintenance records track service and expiry reminders (insurance, PUC, registration, permit). | P2 (expiry reminders: M) |
| BR-44 | Owner analytics: fleet status, upcoming bookings, revenue, deposits held, utilisation. | M (basic) / P2 (full) |
| BR-45 | Rental agreement PDF generated per booking. | P2 |
| BR-46 | Owners toggle instant booking per vehicle or business. | M |

### 2.3 Admin

| ID | Requirement | Pri |
|---|---|---|
| BR-60 | Admins review business applications and approve, reject or request changes, with reasons. | M |
| BR-61 | Admins suspend and reinstate businesses and customers. Suspension hides listings immediately. | M |
| BR-62 | Admins moderate vehicle listings, photos and reviews. | M |
| BR-63 | Admins see all bookings, filterable by status, business, city and date. | M |
| BR-64 | Admins manage reference data: cities, localities, categories, brands and models. | M |
| BR-65 | Admins configure commission plans per business and see the commission ledger. | M (ledger) / P2 (invoicing) |
| BR-66 | Admins handle disputes and complaints with a message thread and an outcome. | P2 (MVP: manual, via notes) |
| BR-67 | Platform analytics: GBV, completed value, revenue, active shops, conversion, demand by area. | P2 |
| BR-68 | Every admin action is audit-logged with actor, reason and before/after values. | M |

## 3. Business rules

| ID | Rule |
|---|---|
| R-01 | A business is publicly discoverable only when `status = approved` and it has at least one approved branch and one active vehicle. |
| R-02 | Before approval, owners may build their profile, branches, vehicles and pricing, but nothing is visible to customers and no marketplace bookings are possible. **Walk-in bookings are allowed** so owners get value from day one. |
| R-03 | A vehicle is bookable only if its business is approved, its branch is active, the vehicle is `active` and `listed`, and its insurance and registration are not expired on the pickup date. |
| R-04 | A pending owner-approval request **holds the vehicle** until the response deadline. Default 60 min, or 15 min when pickup is less than 6 hours away. Owners can choose 15–120 min. |
| R-05 | An unanswered request expires automatically and releases the vehicle. The customer is notified and shown alternatives. |
| R-06 | A turnaround buffer (default 60 min, configurable per branch) is added after each booking's return time. |
| R-07 | Prices are displayed and charged **inclusive of all taxes** the owner is liable for. VandyGo does not add customer-side fees in the MVP. |
| R-08 | Money is stored as integer paise. Every customer-facing amount is rounded to whole rupees. |
| R-09 | The cancellation policy, rate plan and charges are **snapshotted** onto the booking at creation. Later edits by the owner never change existing bookings. |
| R-10 | A review is allowed only for `completed` bookings, within 30 days of completion, once per booking. |
| R-11 | A minimum age per category (default 18 for two-wheelers, 21 for cars) is checked against the customer's date of birth. |
| R-12 | Commission accrues only on `completed` marketplace bookings, not walk-ins created by the owner. |
| R-13 | A customer can hold at most 3 concurrent pending requests, so they cannot hoard inventory. |

## 4. Verification requirements (business)

The admin checklist. Final document requirements must be confirmed with a local advocate and the Puducherry Transport Department during validation.

| Item | Required for approval | Notes |
|---|---|---|
| Owner identity (PAN or government ID) | Yes | Use a masked Aadhaar if Aadhaar is used. Never store a full Aadhaar number. |
| Business proof (Udyam, shop & establishment licence, GST certificate or trade licence) | Any one | |
| Rental operator permission under the Rent a Motor Cycle Scheme, 1997 / Rent a Cab Scheme, 1989, as applicable | **No, optional (decided D2)** | Recorded and reviewed by admins only. Never shown to customers. See MR-01. |
| Shop photos (exterior, signboard) | Yes | Fraud control |
| Bank account / UPI ID for settlements | Only when online payments are enabled (P2) | Verified with a penny-drop via the gateway |
| Per-vehicle RC, insurance, PUC | RC and insurance yes; PUC recommended | Expiry dates are tracked |

## 5. Non-functional requirements

| ID | Requirement |
|---|---|
| NFR-01 | Search API p95 < 400 ms for a city with up to 5,000 vehicles. |
| NFR-02 | The booking-creation API never double-books, under any concurrency (verified by test T-CONC-01). |
| NFR-03 | Availability is 99.5% monthly for the pilot (single region; no multi-region). |
| NFR-04 | RPO ≤ 5 min (managed PostgreSQL point-in-time recovery) and RTO ≤ 4 h. |
| NFR-05 | The customer app is mobile-first. LCP < 2.5 s on a mid-range Android phone over 4G. |
| NFR-06 | WCAG 2.2 AA for the customer and owner apps. |
| NFR-07 | All personal data and documents are stored in India (`ap-south-1` / Bangalore regions) wherever the provider allows. |
| NFR-08 | Every state change on bookings, payments and verification is auditable. |
| NFR-09 | English at launch. All UI strings are externalised so Tamil can be added without code changes. |

## 6. Missing requirements identified

The brief is thorough, but these gaps would cause real problems if left undecided. Each has a recommended default; items marked **Decision needed** need your call.

| ID | Gap | Why it matters | Recommendation |
|---|---|---|---|
| **MR-01** | **Legal status of self-drive rental vehicles.** Indian self-drive rentals operate under the Rent a Motor Cycle Scheme, 1997 and the Rent a Cab Scheme, 1989, which require operator licences and commercial (yellow-on-black) registration.[^1][^2] Many small shops may operate private-plate vehicles. | Listing non-compliant vehicles creates legal and insurance risk for customers and for VandyGo. | **Decided (D2, revised 2026-12-03): optional, admin-only.** A permit is not required to list. Permit status (`not_provided`, `pending`, `verified`, `rejected`, `expired`) and per-vehicle registration type are recorded for internal risk tracking and are visible only to admins (and to the owner for their own business). Customers never see permit information: no badge, no filter, no checkout notice. Marketing and the customer app must not claim shops are permitted or compliant. Revisit if counsel or the Transport Department advises otherwise (see [07 §10](07-authentication-and-security.md#10-indian-regulatory-considerations-)). Rules: BR-69 – BR-72 below. |
| **MR-02** | **Fleet of identical vehicles.** Shops own 6 identical Activas. Customers should not choose between "Activa #3" and "Activa #5". | The UX and the search model depend on it. | Model **units** (`vehicles`) grouped into **offers** (branch + model + rate plan). Customers book an offer and the engine allocates a free unit atomically. Owners can reassign the unit before pickup. |
| MR-03 | **Walk-in / offline customers** without VandyGo accounts. | Owners will not use the calendar unless it holds every booking. | A `business_customers` table holds walk-ins (name + phone). The record links to a platform user if they sign up later. |
| MR-04 | **Turnaround buffer** between rentals (cleaning, fuel, inspection). | Without it, back-to-back bookings are infeasible. | Per-branch buffer included in the reserved range (R-06). |
| MR-05 | **Late returns** that collide with the next booking. | A real-world conflict the database cannot prevent. | The worker detects overdue rentals, tries to extend the occupancy, and alerts the owner to reassign the next booking if extending fails. |
| MR-06 | **Owner response SLA** and auto-expiry. | Without it, requests hold inventory for ever. | R-04 / R-05. The owner's response rate feeds ranking. |
| MR-07 | **Minimum age and licence class** per category (gearless vs geared vs car). | Legal and insurance requirement. | Store the licence classes the customer declares. Owners physically verify at pickup (MVP). Automated DL verification is P2. |
| MR-08 | **Foreign customers**: passport + IDP instead of Indian DL. | Pondicherry has many foreign tourists. | Support `passport` and `international_driving_permit` document types. Owners may opt out of serving foreigners. |
| MR-09 | **Who holds the security deposit.** | Holding customer money as a platform has regulatory implications. | **MVP: the owner collects and refunds the deposit directly.** VandyGo records it. Escrowed deposits only via a licensed payment aggregator's product (P2+). |
| MR-10 | **Fuel policy** (same-to-same vs full-to-full) and fuel charges. | A frequent source of disputes. | A `fuel_policy` field on the rate plan. Fuel charges are line items at return. |
| MR-11 | **Helmets and accessories** (second helmet, phone mount, child seat). | Common add-ons with prices. | P2 `addons` per business. MVP: free-text "included items" on the rate plan. |
| MR-12 | **Delivery/pickup of the vehicle to a hotel.** | Common in Pondicherry. | MVP: a per-branch flat delivery fee and radius. P2: distance bands. |
| MR-13 | **Owner GST registration and tax invoices.** | Owners may or may not be GST-registered. VandyGo's commission is a taxable service. | Store GSTIN if present. Customer-facing prices are tax-inclusive. Commission invoices carry GST as applicable. **Confirm with a Chartered Accountant**, including GST e-commerce operator (TCS) and income-tax TDS (s.194-O) applicability once VandyGo collects payments. |
| MR-14 | **Data retention periods** per data type. | DPDP Act compliance (see [07](07-authentication-and-security.md)). | The retention schedule in [04 §6](04-database-design.md#6-data-retention-schedule). |
| MR-15 | **No-shows** (customer or owner). | Ranking fairness and refunds. | A `no_show` status. Owner no-shows count heavily against reliability. |
| MR-16 | **Holidays and shop closures.** | Pickup times must fall in opening hours. | `branch_hours` plus `branch_closures`. Quotes validate pickup and return times. |
| MR-17 | **Accessibility and language.** | Local staff may prefer Tamil. | Externalised strings, Tamil in P2. |
| MR-18 | **Brand/domain availability.** | `vandygo.com` and "VandyGo" are assumed, not verified. | Check the domain and run a trademark search (IP India) before printing anything. |

[^1]: Rent a Motor Cycle Scheme, 1997 (S.O. 375(E), 12 May 1997), e.g. as reproduced by the AP Transport Department: <https://www.aptransport.org/html/pdf/the_rent_a_motor_cycle_scheme_1997.pdf>. Amendment 2021: <https://morth.gov.in/sites/default/files/notifications_document/SO%203220%28E%29%20-%20Rent%20a%20Motor%20Cycle%20%28Amendment%29%20Scheme%2C%202021_0.pdf>
[^2]: Rent a Cab Scheme, 1989: <https://www.aptransport.org/html/pdf/rent_a_cab_scheme_1989.pdf>. Plate colours: <https://en.wikipedia.org/wiki/Vehicle_registration_plates_of_India>. *These are reference copies; confirm the current Puducherry rules with the Transport Department. This is not legal advice.*

## Addendum: rental permits (decision D2, revised 2026-12-03)

| ID | Requirement | Priority |
|---|---|---|
| BR-69 | Rental permit evidence is **optional** at onboarding. A shop without one can still be approved and listed. | MVP |
| BR-70 | Permit status and validity, and each vehicle's registration type, are visible **only** in the admin app (and to the owner for their own business, in onboarding and settings). | MVP |
| BR-71 | Customer-facing APIs, pages, structured data and notifications never include permit status or registration type. Enforced by the public DTOs and a contract test. | MVP |
| BR-72 | Permit status is not a search filter or ranking factor. | MVP |
| BR-73 | Admins get a "permit status" column and filter in the business list, plus a report of shops without a verified permit, for risk tracking and follow-up. | MVP |
