# 09 — Customer App Specification (`vandygo.com`)

Mobile-first Next.js app. Public pages are server-rendered for SEO and fast first load. Account pages are client-rendered behind a session. MVP scope is marked **M**; Phase 2 items are marked **P2**.

---

## 1. Sitemap

```
/                                   Home: city + dates + category search            M
/pondicherry                        City landing (SEO), popular localities            M
/pondicherry/scooter-rental         Category landing (SEO)                            M
/search?…                           Results: list + map toggle, filters, sort         M
/compare?offers=a,b,c               Side-by-side comparison                           M
/shops/{slug}                       Shop profile                                      M
/shops/{slug}/{offerSlug}?period    Offer (vehicle) detail + quote                    M
/checkout/{quoteId}                 Review & submit booking                           M
/account/login                      Phone → OTP                                       M
/account/profile                    Profile, licence, documents                       M
/account/bookings                   Tabs: Upcoming · Pending · Active · Past · Cancelled  M
/account/bookings/{code}            Booking detail, status timeline, actions          M
/account/bookings/{code}/review     Write review                                      M
/account/notifications              Inbox                                             M
/account/privacy                    Data access log, download, delete account         M (log P2)
/how-ranking-works, /trust, /terms, /privacy, /grievance                              M
```

## 2. Key screens

### 2.1 Home / search bar

- Fields: **Where** (city → optional locality or "near me"), **Pickup** (date + time), **Return** (date + time), **Vehicle type** (chips: Scooter · Bike · Car · Electric).
- Defaults: Pondicherry, tomorrow 10:00 → day after 10:00 (IST). Times are in 30-minute steps.
- Validation: the return must be after pickup, pickup at least 1 h from now, and the maximum span is 90 days.
- "Popular in Pondicherry" strip (cached), plus a trust block: "Verified shops · Deposit shown up front · Real availability".

### 2.2 Results

```
┌─────────────────────────────────────┐
│ Pondicherry · 15 Jan 10:00 → 17 Jan │  [Edit]
│ [Scooter ×] [Filters (2)] [Sort ▾]  │
├─────────────────────────────────────┤
│ ┌───────┐ Honda Activa 6G           │
│ │ photo │ Sea Breeze Rentals ✓ 4.5★ │
│ └───────┘ Mission St · 850 m        │
│  ₹800 total  (₹400/day)             │
│  Deposit ₹1,000 · 120 km/day        │
│  ⚡ Instant  · 3 available    [□ Compare] │
└─────────────────────────────────────┘
```
- Filters (bottom sheet on mobile): price per day (range slider), transmission, fuel, brand, minimum rating, instant only, delivery available, distance (when a location is set).
- Map toggle: MapLibre with clustered branch pins showing the cheapest price at each pin.
- Infinite scroll with cursor. Skeleton cards while loading.
- Empty state: "Nothing free for these dates", then relaxation chips and "Try 16 Jan → 18 Jan (5 options)".

### 2.3 Compare (up to 4) {#compare}

A sticky compare tray at the bottom of results. The compare table has these rows:

| Row | Source |
|---|---|
| Total for your dates / per day | quote |
| Security deposit | rate plan |
| Vehicle (model, year range, fuel, transmission, seats) | model + units |
| Shop, verification, rating (count) | business |
| Pickup location + distance | branch |
| Included km / extra km charge | rate plan |
| Late return fee | rate plan |
| Fuel policy | rate plan |
| Delivery available / fee | branch |
| Cancellation policy (plain language) | policy |
| Documents required | policy |
| Booking type (instant / shop confirms within N min) | business |
| Rental conditions (link to full terms) | policy |

The best value in each numeric row is highlighted. Comparison state lives in the URL, so it can be shared.

### 2.4 Shop profile

Header (logo, name, ✓ Verified, rating, "Responds in ~12 min"), photo gallery, address with map and **Get directions**, opening hours (open/closed now, in IST), contact (call / WhatsApp deep link **after** a confirmed booking, so bookings are not taken off-platform before trust is established; a "Questions? Chat" button can be added in P2), offers grid (with availability if a period is chosen), policies, reviews with owner replies, and a "Report this shop" link.

### 2.5 Offer detail + quote

Gallery, specs, and a price breakdown generated from `POST /quotes` with its line items. Also: deposit, included km, extra charges, cancellation tiers as a timeline ("Free until 14 Jan 10:00 · 50% after"), documents required, what's included (helmet), and pickup location. The CTA is **Book instantly** or **Request to book**, depending on the mode. Changing the dates re-quotes.

### 2.6 Checkout

1. **Sign-in gate** (phone OTP) if needed. The quote is preserved.
2. **Driver details:** name, DOB (age check), licence classes (checkbox: gearless 2W / geared 2W / car). Foreign national toggle → passport + IDP.
3. **Documents:** upload DL front/back if the shop requires it before booking, otherwise "Bring your licence at pickup" (per the shop's policy setting). Uses camera capture on mobile and is compressed client-side before upload.
4. **Review:** all charges, deposit ("paid at the shop, refundable"), terms checkbox, optional note to the shop.
5. **Submit:** a button with a loading state. **No "confirmed" UI is shown until the API responds `201`.**
   - `confirmed` → a confirmation screen with booking code, pickup address, directions, and "add to calendar" (`.ics`).
   - `pending_owner` → a "Request sent" screen with a countdown to `respondBy`, plus "We'll SMS you".
   - `409 VEHICLE_UNAVAILABLE` → "Just booked by someone else", followed by the alternatives returned by the API.
   - `409 PRICE_CHANGED` → show the old and new price, and require the customer to confirm again.

### 2.7 My bookings and detail

- Tabs: **Upcoming** (confirmed), **Pending** (pending_owner, awaiting_payment), **Active**, **Past** (completed, no_show), **Cancelled** (cancelled, rejected, expired).
- Detail: a status timeline (from `booking_status_history`), vehicle and shop, pickup instructions, the plate number once confirmed, the charges table, deposit status, payments and refunds, and the agreement (P2).
- Actions per status: Cancel (with a refund preview first), Contact shop (call or WhatsApp), Get directions, Write a review (completed, within 30 days), Report a problem.

### 2.8 Profile and documents

Profile fields, document upload with status badges (Pending review / Verified / Rejected with reason), and the privacy centre: data access log (who viewed my licence), download my data (P2), delete account.

### 2.9 Rental permits are not shown (decision D2)

Customers never see permit status or registration type: no badge, filter, notice or page. "✓ Verified" means only that the business passed VandyGo's onboarding review (identity, business proof, location, vehicles), and `/trust` must say exactly that, without implying permits or legal compliance.

## 3. Customer-facing states and copy rules

| Situation | Copy pattern |
|---|---|
| Pending | "Request sent to Sea Breeze Rentals. They usually reply in 12 min. We'll hold this scooter for you until 14:30." |
| Expired | "Sea Breeze didn't respond in time, so your request was cancelled and you haven't been charged. Here are similar scooters available now:" |
| Rejected | "Sea Breeze can't take this booking (Vehicle under maintenance). Similar options:" |
| Unavailable at submit | "Someone booked the last one a moment ago." |
| Deposit | Always "Refundable deposit ₹1,000, paid at pickup" (MVP) |

## 4. Non-functional

- Performance budgets: JS under 170 KB gzipped on landing and search pages, LCP under 2.5 s on Moto G-class devices over 4G, images as responsive WebP/AVIF from the CDN.
- PWA basics: installable manifest, offline fallback page, cached booking detail for showing at pickup.
- Accessibility: all controls keyboard-accessible, 44 px touch targets, contrast AA, form errors announced.
- SEO: city, locality and category landing pages with structured data (`LocalBusiness`, `Product`/`Offer`, `AggregateRating` only from real reviews), sitemap, canonical URLs.
- i18n: `next-intl`, English at launch, Tamil (P2), INR formatting with `en-IN` (₹1,00,000).
