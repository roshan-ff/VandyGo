# 13 — Payment & Commission System

> ⚖️ Payment flows involving third-party funds are regulated (RBI payment aggregator framework), and tax treatment (GST, TCS, TDS) needs a Chartered Accountant's confirmation. This design keeps VandyGo **out of the flow of customer funds** until a licensed gateway's marketplace product is in place.

---

## 1. Concepts kept strictly separate

| Concept | Meaning | Who holds the money (MVP) | Who holds it (P2) |
|---|---|---|---|
| **Collection** | Customer pays for a booking | The owner (cash/UPI/card at the shop) | Payment gateway (PA), on behalf of the owner |
| **Settlement** | Funds move to the owner's bank | n/a (the owner already holds it) | Gateway settles to the owner's linked account (split) |
| **Deposit** | Refundable security amount | The owner, collected at pickup | The owner by default. Gateway hold or escrow only if the PA product supports it. |
| **Deposit refund** | Returned after inspection | The owner returns it (cash/UPI) | Same, or a gateway refund if collected online |
| **Commission** | VandyGo's fee | The owner pays VandyGo monthly against an invoice | Deducted at split time (gateway transfers the commission to VandyGo's account) |

## 2. Phase plan

| Phase | What happens | Why |
|---|---|---|
| **MVP (pilot)** | No online payments. Customers pay the owner at pickup. Owners **record** payments and refunds in the dashboard. Commission accrues in a ledger and is invoiced monthly (and waived for founding partners). | Zero regulatory complexity. Owners keep their existing cash/UPI habits. Fastest path to the first bookings. |
| **P2** | Optional **online advance** (e.g. 20–30% or one day's rent) at booking through Razorpay Route or Cashfree Easy Split. The owner's share settles to their linked account and the commission goes to VandyGo. | Reduces no-shows, makes commission collection automatic, builds customer trust. |
| **P3** | Full prepayment option, deposit pre-authorisation where supported, automated refunds | After volume justifies it |

## 3. MVP money recording

### Data

- `payments` (money in): purpose ∈ {advance, rental, additional_charges, deposit}, method ∈ {cash, upi_direct, card_at_shop, bank_transfer}, `received_by = business`.
- `deposits`: required, collected, deducted, refunded, and a status that follows from them.
- `refunds` (money out): deposit_return, cancellation, overcharge.
- `booking_charges`: everything owed.

**Balance per booking** = Σ charges (non-voided) − Σ payments (excluding the deposit purpose) + Σ refunds of purpose overcharge/cancellation.
**Deposit refundable** = collected − deducted − refunded.

### Owner flows

- At pickup: record the deposit collected plus any rental paid.
- At return: post-rental charges → choose "deduct from deposit" or "collect separately" → record the refund.
- Partial payments are allowed. The booking shows "Balance due ₹300" until it is settled.

## 4. P2 online payments (design)

### Gateway choice

| | Razorpay Route | Cashfree Easy Split |
|---|---|---|
| Split to sub-merchants | Yes (linked accounts) | Yes (vendors) |
| Commission deduction | Via transfer amounts | Commission per vendor at transaction time[^cf] |
| Refund before split | Supported | Supported (refund before split goes straight back to the customer)[^cf] |
| Pricing | Custom, layered on MDR[^rzp] | Custom; marketing page shows introductory rates of roughly 0.2–0.25% for split, basis unclear[^cfp] |
| Onboarding of owners | KYC of each linked account through the gateway | Vendor KYC through the gateway |

**Decision:** get quotes from both during validation (month 2). Choose on (1) owner onboarding friction (small proprietors), (2) total effective cost including MDR, and (3) refund and dispute tooling. The code uses a `PaymentGateway` interface with the methods `createOrder`, `verifyWebhook`, `fetchPayment`, `refund` and `createLinkedAccount`.

### Flow

```mermaid
sequenceDiagram
  actor C as Customer
  participant API
  participant GW as Gateway (PA)
  participant W as Worker
  C->>API: POST /me/bookings (instant + advance)
  API->>API: tx: occupancy hold 15 min, status=awaiting_payment
  API->>GW: create order (amount, transfers: owner X, platform Y, on_hold until pickup?)
  API-->>C: orderId, gateway checkout params
  C->>GW: pays (UPI/card)
  GW-->>API: webhook payment.captured (signed)
  API->>API: store gateway_events (unique) → 200
  W->>GW: fetch payment (verify amount/order)
  W->>API: tx: payments row, firm occupancy, status=confirmed
  W-->>C: notify confirmed
```

Edge cases:
- **Webhook arrives after the hold expired:** re-acquire or refund automatically ([12 §3.5](12-booking-and-availability-engine.md#35-late-payment-after-hold-expiry-p2)).
- **Customer cancels:** the refund amount comes from the policy snapshot. If the transfer to the owner has not been released, the refund comes from the unsplit amount. If it has been released, the gateway's transfer reversal is used. Hold transfers until pickup where the product supports it.
- **Duplicate webhooks:** unique `(gateway, event_id)` and unique `gateway_payment_id`.
- **Reconciliation job (daily):** compare gateway settlements with `payments` and flag mismatches to finance.

## 5. Commission model

### Calculation (per completed marketplace booking)

```
base         = Σ booking_charges where kind IN ('rental','delivery','extra_km','late_return','discount')
               (excludes deposit, damage, fuel, cleaning: pass-through costs, not platform-generated revenue)
commission   = clamp(round(base × rate_bps / 10000), min_commission, max_commission)
tax          = GST on commission as applicable (rate from settings; CA to confirm)
gatewayFee   = actual fee from gateway (P2), recorded for platform P&L
ownerEarning = base − commission (− gatewayFee if passed through, per contract)
```

Accrued **only** on `completed` bookings in channels covered by the plan (default: marketplace only). A completed booking later refunded through a dispute reverses its ledger row (`status = reversed`).

### Tracked metrics

| Metric | Definition |
|---|---|
| Booking amount (GBV) | `grand_total_paise` of bookings created (all statuses) |
| Completed booking value | Σ final charges of completed bookings |
| Platform commission | Σ `platform_commissions.commission_paise` (accrued/invoiced/paid) |
| Owner earnings | Completed value − commission |
| Payment gateway charges | Σ `payments.gateway_fee_paise` (P2) |
| Refunds | Σ `refunds.amount_paise` by reason |
| Platform revenue | Commission + subscriptions − waived (net of GST collected) |

## 6. Monetization analysis

### Options compared

| Criterion | A. Subscription | B. Commission | C. Hybrid |
|---|---|---|---|
| **Owner acquisition** | ❌ Hard: owners pay before seeing any bookings | ✅ Easy: pay only when VandyGo delivers | ⚠️ Medium |
| **Customer acquisition** | Neutral | Neutral (not passed to customers) | Neutral |
| **Revenue predictability** | ✅ High | ❌ Seasonal (Pondicherry peaks: weekends, Dec–Jan, long weekends) | ✅ Base + upside |
| **Alignment of incentives** | ⚠️ Platform paid even with no bookings, so churn follows | ✅ Platform earns when owners earn | ✅ |
| **Collection without payment split** | ✅ Simple UPI monthly | ⚠️ Invoice per month, risk of non-payment | ⚠️ |
| **Disintermediation risk** (customer goes direct next time) | ✅ None | ❌ High: repeat customers bypass via WhatsApp | ⚠️ Medium |
| **Gateway fees** | Small (one monthly charge) | Paid on every booking once online (MDR on the full amount) | Both |
| **Operational cost** | Low | Ledger, invoicing, reconciliation | Highest |
| **Fits the "owner software" value** | ✅ Owners pay for the dashboard (walk-ins too) | ❌ Dashboard is free value | ✅ |

### Recommendation: a staged hybrid

| Stage | Offer to owners | Rationale |
|---|---|---|
| **Pilot, months 0–6** ("Founding partners", first 10–15 shops) | **Free.** 0% commission, no subscription. A written agreement that pricing will not exceed the standard plan for 12 months after the pilot ends. | Removes every objection. Validation targets are about behaviour (do they keep availability accurate, do customers book), not revenue. |
| **Launch, from month 7** | **Commission 8% on completed marketplace bookings**, capped at ₹300 per booking. Walk-in and phone bookings are free. Dashboard free. | Pay-for-results, with a percentage clearly below the 25–35% platform shares common in fleet and P2P models (see [20](20-competitive-analysis.md)). The cap keeps long rentals fair. |
| **Once volume is proven** (P2 payments live) | Add an optional **"Pro" subscription (₹499–₹999/month, to be validated)**: staff accounts, multi-branch, agreements, maintenance, WhatsApp automation, analytics. Pro members get a reduced commission (e.g. 5%). | Predictable revenue from owners who use VandyGo as their operating system. The reduced commission counters the disintermediation incentive. |

**Do not** charge customers a convenience or platform fee at launch. Tourists compare totals, and a fee makes VandyGo look more expensive than walking in.

**Countering disintermediation:** charge commission only on marketplace-sourced bookings, keep it low, make repeat bookings easier on VandyGo than on WhatsApp (saved KYC, instant confirmation, deposit transparency, dispute support), and give owners value beyond leads (calendar, walk-in tracking).

All prices above are hypotheses to test in the validation interviews ([21](21-customer-validation-plan.md)).

[^rzp]: Razorpay, enterprise pricing and split payments (blog): <https://razorpay.com/blog/enterprise-payment-gateway-pricing-volume-tiers-india/>; Route product: <https://razorpay.com/route/>
[^cf]: Cashfree Easy Split docs: <https://www.cashfree.com/docs/payments/split/overview>, FAQ: <https://www.cashfree.com/docs/payments/split/faq>
[^cfp]: Cashfree Easy Split product page: <https://www.cashfree.com/easy-split/split-payment-gateway/>. Figures as shown on the page when checked on 2026-12-03; confirm with Cashfree sales.
