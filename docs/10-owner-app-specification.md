# 10 — Owner App Specification (`owners.vandygo.com`)

The owner app is a business dashboard: desktop-first layout, but **fully usable on a phone**, because most Pondicherry owners will run it from a phone at the shop counter. The design bar: **recording a walk-in booking must be faster than writing it in a notebook** (under 30 seconds).

---

## 1. Navigation

Sidebar on desktop, bottom tab bar plus a "More" sheet on mobile.

| Section | Path | MVP |
|---|---|---|
| Today | `/` | M |
| Bookings | `/bookings` | M |
| Calendar | `/calendar` | M |
| Vehicles | `/vehicles` | M |
| Pricing | `/pricing` | M |
| Customers | `/customers` | M (basic) |
| Payments | `/payments` | M (basic) |
| Maintenance | `/maintenance` | P2 (blocks: M) |
| Reviews | `/reviews` | M |
| Analytics | `/analytics` | M (basic) |
| Business settings | `/settings` (profile, branches, hours, policies, verification, team, billing) | M (team: P2) |

A business switcher appears in the header for users with several businesses. A branch filter appears when a business has more than one branch.

## 2. Onboarding (Workflow A)

A guided checklist that stays visible until the business is approved:

```
Set up Sea Breeze Rentals                              60% ▓▓▓▓▓▓░░░░
 ✅ 1. Business details
 ✅ 2. Shop location & hours          (map pin drop, hours grid)
 ✅ 3. Rental policy                  (pick a template: Flexible / Moderate / Strict, then edit)
 ⬜ 4. Verification documents          (owner ID, business proof, shop photos; rental permit optional; only VandyGo admins see it)
 ⬜ 5. Pricing                         (create rate plan from template: Scooter / Bike / Car)
 ⬜ 6. Add vehicles                    (at least 1; bulk-add identical units)
 ⬜ 7. Submit for review               → "Usually reviewed within 1 business day"
```

- **Bulk add units:** "Add 6 × Honda Activa 6G" → one form for shared fields, then a quick list for 6 registration numbers.
- A banner explains what works before approval: walk-in bookings and calendar yes; marketplace listing no ([02 §4](02-marketplace-architecture.md#what-owners-can-do-before-approval-workflow-a-rule)).
- If changes are requested, the specific fields and documents are flagged with the admin's note.

## 3. Today (home)

```
Good morning, Ravi                     [+ New booking]
┌ Needs action (3) ─────────────────────────────────┐
│ ⏱ Request VG-7K3M9Q · Activa · 15–17 Jan · ₹800   │
│   Respond in 42 min       [Reject]  [Accept]      │
│ 🔁 Return due 11:00 · VG-2B8 · Jupiter TN01AB…    │
│ ⚠ Insurance expires in 7 days · TN01CD4455        │
└───────────────────────────────────────────────────┘
Pickups today (4)   Returns today (3)   On rent now (11)
Fleet: 18 available · 11 rented · 1 maintenance
Deposits held: ₹24,000       Collected this week: ₹31,400
```

## 4. Bookings

- List with tabs: **Requests** (pending_owner, sorted by `respondBy` with a live countdown), **Upcoming**, **On rent**, **Completed**, **Cancelled**. Search by code, phone or name.
- **Booking detail:** customer (name, phone, KYC status badge, "View licence" button, past bookings with this shop, private notes), vehicle unit with **Change vehicle** (reassign), period with **Extend**, charges, payments, deposit, status timeline, actions.
- **Accept / Reject:** one tap. Rejection requires a reason code (vehicle unavailable, maintenance, documents insufficient, customer not eligible, other), and the customer receives the reason category, not free text.
- **New booking (walk-in/phone):** pick dates → see free units → pick a unit → enter the customer's phone (autocompletes existing customers) and name → the price is prefilled from the rate plan (editable with a discount line) → save. Mark it as picked up immediately if the customer is at the counter.

### Pickup flow (phone-optimised wizard)

1. Verify identity: show the uploaded DL (if any) with a checkbox "Licence checked in person". Optionally photograph the licence if it was not uploaded.
2. Vehicle condition: odometer, fuel gauge slider (0–100%), checklist (helmet ×N, mirrors, documents in vehicle), 4 photo slots (front, back, left, right) plus extras.
3. Money: deposit collected (method), rental/advance collected (method, UPI reference).
4. Agreement: P2. A PDF with customer acceptance on the owner's device. MVP: a checkbox confirming the paper agreement was signed.
5. **Start rental** → status `active`.

### Return flow

1. Odometer, fuel and photos. The pickup photos are shown side by side for comparison.
2. Auto-computed: km driven, extra km charge, late hours and fee.
3. Add charges: fuel, damage (photo required), cleaning, other.
4. Settlement summary: rental paid, extra charges, **deposit held → deductions → refund due**.
5. Record payments and the deposit refund (cash / UPI / partial).
6. **Complete rental.**

## 5. Calendar

- Gantt-style rows = units (grouped by model), columns = days (7 or 14-day view on desktop; a 3-day view or day list on mobile).
- Bars: confirmed (solid), pending request (striped with a countdown), active (solid with a pulse), maintenance (grey hatched), manual block (grey), turnaround buffer (light tail).
- Interactions: tap an empty slot → New booking / Block. Drag a booking to another unit row → reassign (P2; button in the MVP). Tap a bar → the booking sheet.
- Conflicts are impossible by construction. When an action conflicts, the API's 409 response is shown with the specific conflicting bookings.

## 6. Vehicles

- List grouped by model, showing per-unit status (Available now / On rent / Reserved / Maintenance / Inactive / Draft), registration number, and document expiry warnings.
- Vehicle form: model (search the catalog; "Can't find your model?" sends a request to the admin), registration number (normalised; uniqueness error says "already listed on VandyGo; contact support if this is your vehicle"), registration type, year, colour, odometer, branch, rate plan, listed toggle, instant booking override, photos (drag to sort, the first is the cover), documents with expiry dates.
- Moderation status badge for new listings (when admin review is required).
- Archive (soft) instead of delete. Units with future bookings cannot be archived.

## 7. Pricing

- Rate plans list → editor: hourly (with minimum hours), daily, weekly, monthly, deposit, included km/day, extra km, late fee per hour, grace minutes, fuel policy, included items, rental policy.
- Rules: Weekend price (Sat/Sun or custom days); Seasons (date range + daily price + label, e.g. "Christmas–New Year"); Specific dates.
- **Live preview** panel: pick any period → the exact customer-facing quote with line items, using the same engine the customer sees.
- Warning when a change affects existing bookings: "This won't change 7 existing bookings (prices are locked at booking time)."

## 8. Customers

A list of business customers (marketplace and walk-in) with bookings count, last rental, outstanding amount and a blocked flag. Detail: contact, KYC status, rental history with this shop only, private notes, and block/unblock (blocked customers' requests are auto-rejected with a neutral message).

## 9. Payments

- Ledger of payments and refunds by date, method and booking. Filters: method, purpose.
- Summary cards: collected (period), deposits currently held, refunds pending, outstanding customer balances.
- Clearly separated sections: **Collected by you** (cash/UPI/card at shop; the MVP case) vs **Collected online via VandyGo** (P2) and **Settlements to your bank** (P2, from the gateway).
- Platform charges: commission ledger and monthly statements ("Founding partner: ₹0 commission until 30 Jun 2027").

## 10. Analytics (MVP basic)

Fleet utilisation % (rented hours ÷ available hours), bookings by channel (marketplace vs walk-in), revenue by week, top models, average rating, response time and acceptance rate (with a note that these affect ranking), and demand signals: "23 searches for scooters in White Town last week found no availability".

## 11. Settings

Business profile (with a "changes require re-review" indicator on sensitive fields), branches (address, pin, hours, closures, turnaround, delivery radius/fee), rental policies, booking settings (instant booking default, response SLA 15–120 min, documents required before booking vs at pickup, serves foreign nationals), notifications (SMS/WhatsApp/email per event), team (P2), verification status and documents, billing.

## 12. Notifications for owners

New requests trigger SMS (MVP) or WhatsApp (P2) **plus** an in-app sound and notification when the dashboard is open, and web push (P2, PWA). A reminder is sent at T−15 min before the response deadline. A daily 8:00 IST digest lists pickups and returns.
