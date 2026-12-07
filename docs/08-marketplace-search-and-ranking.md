# 08 — Marketplace Search & Ranking

## 1. Goals

1. **Correct:** results contain only offers with at least one unit free for the **entire** requested period, including the turnaround buffer.
2. **Fast:** p95 under 400 ms at 5,000 vehicles per city (NFR-01), with no search engine to operate.
3. **Fair:** ranking is explainable, cannot be bought silently, and rewards reliability, not just low prices.

## 2. Why PostgreSQL + PostGIS (not Elasticsearch or Algolia)

| Need | PostgreSQL | Dedicated search engine |
|---|---|---|
| Availability (range overlap per unit) | Native (`&&`, GiST) | Must sync every booking change in near-real time, so it is eventually consistent and can show stale availability |
| Distance | PostGIS `ST_DWithin` / `ST_Distance` on `geography` | Supported |
| Facets on ~10 structured fields | Plain indexed columns | Overkill |
| Full-text | Not needed at MVP (structured filters; brand/model are picklists) | Strong, but unused |
| Ops cost for one developer | Zero extra | One more cluster plus a sync pipeline |

**Decision: PostgreSQL + PostGIS.** **Why PostGIS is justified:** "nearest shop" sorting, radius filters, delivery-radius checks and locality polygons are core features. Implementing them with haversine maths in SQL loses index support. PostGIS is available on managed PostgreSQL providers. ⚠️ Confirm `postgis` and `btree_gist` are enabled on the chosen plan before provisioning ([18](18-deployment-guide.md)).

## 3. The search query

Executed as one statement. Parameters: `:city_id`, `:point` (optional), `:radius_m`, `:pickup`, `:return`, and filters.

```sql
WITH params AS (
  SELECT tstzrange(:pickup, :return, '[)') AS want
),
eligible_units AS (
  SELECT v.id AS vehicle_id, v.branch_id, v.model_id, v.rate_plan_id,
         br.business_id, br.turnaround_minutes, br.location
    FROM vehicles v
    JOIN branches   br ON br.id = v.branch_id AND br.is_active AND br.archived_at IS NULL
    JOIN businesses b  ON b.id = br.business_id AND b.status = 'approved'
    JOIN vehicle_models m ON m.id = v.model_id
   WHERE v.status = 'active' AND v.is_listed AND v.moderation_status = 'approved' AND v.archived_at IS NULL
     AND v.insurance_valid_until    >= (:pickup AT TIME ZONE 'Asia/Kolkata')::date
     AND v.registration_valid_until >= (:pickup AT TIME ZONE 'Asia/Kolkata')::date
     AND br.city_id = :city_id
     AND (:point IS NULL OR ST_DWithin(br.location, :point, :radius_m))
     AND (:categories IS NULL OR m.category_id = ANY(:categories))
     AND (:transmission IS NULL OR m.transmission = :transmission)
     AND (:fuels IS NULL OR m.fuel = ANY(:fuels))
     AND (:brands IS NULL OR m.brand_id = ANY(:brands))
     AND (:min_rating IS NULL OR b.rating_avg >= :min_rating)
),
free_units AS (
  SELECT e.* FROM eligible_units e, params p
   WHERE NOT EXISTS (
     SELECT 1 FROM vehicle_occupancies o
      WHERE o.vehicle_id = e.vehicle_id
        AND o.released_at IS NULL
        AND (o.hold_expires_at IS NULL OR o.hold_expires_at > now())   -- expired holds count as free
        AND o.period && tstzrange(lower(p.want),
                                  upper(p.want) + make_interval(mins => e.turnaround_minutes), '[)')
   )
)
SELECT branch_id, model_id, rate_plan_id, business_id,
       count(*) AS available_units,
       min(ST_Distance(location, :point)) AS distance_m      -- null if no point
  FROM free_units
 GROUP BY branch_id, model_id, rate_plan_id, business_id;
```

**Pipeline in the API:**
1. Run the query above, which returns candidate **offers** (typically fewer than 500 per city).
2. Load the rate plans and rules for those offers in one query. Compute the **exact** total for the requested period with `pricing.quote()` in TypeScript, the same function used for booking, so search and checkout prices always match.
3. Apply the price filter and the sort or ranking in memory.
4. Paginate with an opaque cursor encoding `(sortKey, offerId)`.
5. Hydrate the page with images and business info (two batched queries).

At pilot and city scale (hundreds to low thousands of offers), in-memory pricing and ranking is a few milliseconds and keeps the logic in one tested code path. **Scale path:** when a city exceeds about 2,000 offers, add a `search_offer_index` table holding precomputed per-day base prices and ranking signals (refreshed on write), and push price sort and filter into SQL.

### Indexes used

- `vehicles_search_idx` (partial) for eligible units
- `branches_city_idx`, `branches_location_gix` (GiST) for the city and radius filters
- The exclusion constraint's GiST `(vehicle_id, period)` index serves the `NOT EXISTS` overlap probe, one index lookup per unit.

### Caching

- Public search responses: `Cache-Control: public, max-age=30, stale-while-revalidate=60` at the CDN, keyed on the full query. Thirty seconds of staleness is acceptable because **booking re-validates**.
- Shop profile and offer pages use Next.js ISR with tag revalidation when the owner edits.

## 4. Sorting options

| Sort | Definition | Tie-breakers |
|---|---|---|
| **Recommended** (default) | Score below | price ↑, offerId |
| Lowest price | Total price for the requested period ↑ | rating ↓ |
| Highest rating | Bayesian rating ↓ (not the raw average, so 1 review of 5★ does not top 200 reviews at 4.7) | review count ↓ |
| Nearest | Distance from the chosen point ↑ (only when a point is given) | price ↑ |
| Most popular (P2) | Completed bookings for the offer's business and model over the last 60 days ↓ | rating ↓ |

## 5. "Recommended" ranking (version `r1`)

```
score = 0.30 · priceScore
      + 0.25 · qualityScore
      + 0.20 · reliabilityScore
      + 0.15 · distanceScore      (weight moves to price/quality when no location given)
      + 0.10 · freshnessBoost
```

| Component | Formula (each normalised 0..1 within the result set) |
|---|---|
| `priceScore` | `1 − (total − minTotal)/(maxTotal − minTotal)` within the **same category**. Comparing a car with a scooter is meaningless. |
| `qualityScore` | Bayesian rating: `(C·m + Σratings)/(C + n)` with prior mean `m = 4.0`, `C = 10`, scaled from 1–5 to 0–1 |
| `reliabilityScore` | `0.5·responseRate30d + 0.3·(1 − ownerCancellationRate90d) + 0.2·instantBookingBonus`. New businesses get neutral defaults (0.7) until 10 requests. |
| `distanceScore` | `exp(−distanceM / 3000)` (a 3 km decay constant suits Pondicherry's compact core) |
| `freshnessBoost` | 1.0 for businesses approved in the last 60 days, decaying linearly to 0 by day 120. Helps new shops get their first reviews. |

**Fairness rules:**
1. **No paid placement in the MVP.**
2. If sponsored listings are ever introduced: they are labelled "Sponsored", limited to 1 per page in a fixed slot, must satisfy **all** of the customer's filters and availability, and never change the organic order.
3. Platform commission tier or subscription plan **never** enters the score.
4. The ranking version (`rankingVersion`) is returned with each search for analysis. Weights are platform settings, changed only with a recorded reason.
5. A plain-language "How we rank results" page is published in the customer app.
6. Shop-level diversity: at most 3 offers from the same business in the top 10 when sorting by recommended. Further offers are interleaved down, which stops one large fleet flooding page one.

## 6. Search UX contract

- If a period has no results: show the nearest alternatives. (a) The same dates with filters relaxed, with chips showing which filter to drop. (b) The next available time for popular offers, via a ±1 day probe query.
- Results show the **total for the trip**, with per-day as secondary text, because comparing totals is what customers actually need.
- The deposit is always visible on the card, which is a key Pondicherry pain point.
- "Available units: 1 left" appears only when it is accurate at query time, with no fake urgency.

## 7. Analytics events (for conversion and demand)

`search_performed` (city, locality, period length, category, result count), `offer_viewed`, `compare_added`, `quote_created`, `booking_submitted`, `booking_confirmed`, `search_zero_results`. These are stored in our own `analytics_events` table (P2) or a privacy-friendly analytics tool (e.g. self-hosted Umami or Plausible). No third-party ad trackers in the MVP. Zero-result searches by locality and date form the **demand map** shown to owners and admins.
