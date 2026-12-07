# 00 — Product Overview

| | |
|---|---|
| **Product** | VandyGo, a multi-vendor vehicle rental marketplace |
| **Launch market** | Pondicherry (Puducherry), with Auroville, Villianur and nearby areas |
| **Expansion** | Other tourist-heavy Indian cities, then nationwide |
| **Document status** | Draft v1.0 for approval |
| **Last updated** | 2026-12-03 |

---

## 1. The problem

A visitor who wants to rent a scooter in Pondicherry today usually:

1. Searches Google Maps or travel blogs for "bike rental Pondicherry".
2. Messages four or five shops on WhatsApp, one at a time.
3. Waits for replies about availability, price and deposit, and each shop answers in a different format.
4. Compares the answers by hand, often while walking between shops.
5. Turns up and finds the advertised vehicle has gone, or that the deposit or conditions differ from what was said.

Rental shop owners have the mirror-image problem:

- Booking requests are spread across WhatsApp, phone calls, walk-ins and aggregator listings.
- Availability lives in a notebook or the owner's head, so double-promising a vehicle is common.
- Deposits, damage and extra-km charges cause disputes because nothing was recorded at pickup.
- Small shops have no cheap way to be found by customers who are not walking past.

## 2. The solution

VandyGo is **one place to find, compare and book vehicles from many verified local rental businesses.** Each business also gets **a full management system** for running its fleet.

| For customers | For owners | For the platform |
|---|---|---|
| One search across many shops | Free listing in a verified marketplace | Verification and trust layer |
| Real availability for the chosen dates | Shared calendar that prevents double-booking | Moderation, disputes, fraud controls |
| Price, deposit and conditions shown before booking | Booking requests with accept/reject | Commission and subscription billing |
| Booking status they can track | Pickup/return records with photos | Marketplace analytics |
| Verified reviews from real renters | Payment and deposit tracking | |

## 3. What makes VandyGo different

The aim is not to be another chain operator such as Royal Brothers or ONN Bikes, which own or manage their fleets. VandyGo is a **marketplace for the existing independent shops**, plus the **operations software** they need to take part reliably. The two reinforce each other:

- Owners use the dashboard for **all** their bookings, including walk-ins and WhatsApp. That keeps their marketplace availability accurate.
- Accurate availability is the thing customers cannot get today, so it is the core of the customer value.

A fuller analysis, with citations, is in [20-competitive-analysis.md](20-competitive-analysis.md).

## 4. Users and personas

| Persona | Description | Primary goal |
|---|---|---|
| **Weekend tourist** (Chennai/Bengaluru, 22–35) | Arrives by bus or car for 2–3 days, books on mobile | A reliable scooter near White Town at a fair price, without haggling |
| **Long-stay visitor** (Auroville volunteer, remote worker) | Stays weeks or months | A good weekly or monthly rate and a reasonable deposit |
| **Foreign tourist** | May hold an International Driving Permit | Clear rules on documents and a trustworthy shop |
| **Small shop owner** (5–30 vehicles) | Runs the shop personally and uses WhatsApp heavily | More bookings, fewer no-shows and disputes, simple tools |
| **Multi-branch operator** (30+ vehicles, 2+ locations) | Has front-desk staff | Staff permissions, branch-level inventory, reports |
| **Platform admin** (VandyGo team) | Initially the founder | Verify shops quickly, resolve disputes, keep the marketplace trustworthy |

## 5. Product principles

1. **Never promise what the database has not secured.** A vehicle is shown as booked only after the reservation transaction commits.
2. **Show the full price up front.** Rental, deposit, delivery and the main extra charges (km, late return) appear before the customer commits. There are no hidden platform fees.
3. **Verified means verified.** A business appears publicly only after document review by an admin.
4. **Owner-first operations.** If the owner dashboard is not faster than WhatsApp plus a notebook, owners will not keep availability up to date, and the marketplace fails.
5. **Fair ranking.** Paid placement never silently outranks relevance, and any sponsored result is labelled.
6. **Least data, least access.** Collect only the KYC data rental needs. Owners see a customer's documents only for that customer's booking with them.
7. **Built for one developer.** Prefer boring, well-documented technology. Avoid infrastructure that needs an on-call team.

## 6. Success metrics

| Stage | Metric | Target (validation target, not a promise) |
|---|---|---|
| Validation (day 30) | Shops agreeing to a pilot | ≥ 5 |
| Pilot (month 3) | Vehicles listed and kept up to date | ≥ 50 |
| Pilot (month 3) | Completed marketplace bookings | ≥ 25 |
| Pilot | Owner response time to requests (median) | < 30 minutes |
| Pilot | Bookings rejected for "not actually available" | < 5% |
| Pilot | Owners using the dashboard for walk-ins too | ≥ 3 of 5 |
| Growth | Search-to-booking conversion | ≥ 3% |
| Growth | Repeat customers (90 days) | ≥ 15% |

## 7. Scope of this plan

The plan covers product, architecture, data model, API, security, UX, MVP scope, roadmap, testing, deployment, cost, competition and validation. **No application code** is part of this phase. Implementation starts only after approval, with the first milestone described in [16-development-roadmap.md](16-development-roadmap.md).
