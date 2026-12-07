# GitHub Milestones

Create these milestones in the repository once implementation is approved. The estimates assume one developer (see [../16-development-roadmap.md](../16-development-roadmap.md)).

| # | Milestone | Duration | Goal | Exit criteria | Issues |
|---|---|---|---|---|---|
| M0 | Foundations | 2 wks | Deployable skeleton, CI, database, observability | `/health` live on staging; CI runs migrations against PostGIS; 3 apps deployed on subdomains | VG-001 – VG-010 |
| M1 | Identity & business onboarding | 3 wks | Owners can sign up, onboard and be approved | Owner → submit → admin approve, end to end on staging; T-ISO harness passing | VG-011 – VG-024 |
| M2 | Fleet, pricing & availability engine ⭐ | 4 wks | Model a real fleet; never double-book | **T-CONC suite green** (hard gate); pricing property tests green | VG-025 – VG-038 |
| M3 | Search & discovery | 3 wks | Customers find and compare available vehicles | Search p95 < 400 ms on 5k vehicles; compare and shop profile live | VG-039 – VG-050 |
| M4 | Booking lifecycle ⭐ | 4 wks | Instant and request bookings with expiry | T-CONC, T-EXP, T-CANCEL, T-KYC green; E2E journeys 1–2 green | VG-051 – VG-066 |
| M5 | Admin, notifications & trust | 3 wks | The marketplace can be operated | All MVP notifications delivered; admin queues working | VG-067 – VG-078 |
| M6 | Operations: pickup/return, payments, reviews | 3 wks | The full rental lifecycle | E2E journeys 3–6 green; T-PAY, T-REV, T-COM green | VG-079 – VG-090 |
| M7 | Pilot hardening & launch | 2 wks | Production launch with 5 shops | Release gates ([../17-testing-strategy.md §6](../17-testing-strategy.md#6-release-gates)); restore drill done; legal pages reviewed | VG-091 – VG-100 |

## Labels

`area:customer` `area:owner` `area:admin` `area:api` `area:worker` `area:db` `area:infra` `area:ui` `area:security` `area:docs`
`type:feature` `type:test` `type:chore` `type:spike`
`priority:p0` (blocks milestone) `priority:p1` `priority:p2`
`risk:concurrency` `risk:privacy` `risk:money`
