# 06 — API Specification

The REST/JSON API is served by `apps/api`. Request and response shapes are Zod schemas in `packages/contracts`. An OpenAPI 3.1 document is generated from them at build time (`/v1/openapi.json`, non-production only). The Postman collection is at [postman/vandygo.postman_collection.json](postman/vandygo.postman_collection.json).

---

## 1. Conventions

| Topic | Convention |
|---|---|
| Base URLs | `https://api.vandygo.com/v1` (public, customer and owner routes) · `https://admin-api.vandygo.com/v1` (admin routes only) |
| Format | JSON, `camelCase` fields, UTF-8 |
| Auth | HttpOnly, Secure, SameSite=Lax session cookie set on the API host: `vg_c` (customer), `vg_o` (owner), `vg_a` (admin). Frontends call with `credentials: 'include'`. |
| CSRF | SameSite=Lax plus a required `X-VG-Client: customer|owner|admin` header on every mutating request. CORS is restricted to the matching exact origin, so a cross-site form cannot set the header. |
| Money | `{ "amountPaise": 40000, "currency": "INR" }`. Display strings are never trusted. |
| Time | ISO-8601 with offset. Clients send IST (`2027-01-15T10:00:00+05:30`). The API returns UTC `Z`, and frontends render in `Asia/Kolkata`. |
| IDs | UUID strings. Bookings also have a human-readable `code` (`VG-7K3M9Q`). |
| Pagination | Cursor-based: `?limit=20&cursor=…` → `{ data: [], nextCursor }` |
| Idempotency | `Idempotency-Key: <uuid>` **required** on `POST` for bookings, payments, refunds and cancellations. Optional elsewhere. |
| Errors | RFC 9457 `application/problem+json` (below) |
| Versioning | URL prefix `/v1`. Breaking changes go to `/v2`, and the old version is kept for at least 6 months. |
| Rate limits | Headers `RateLimit-Limit`, `RateLimit-Remaining`, `RateLimit-Reset`; `429` with `Retry-After` |

### Error shape

```json
{
  "type": "https://docs.vandygo.com/errors/vehicle-unavailable",
  "title": "Vehicle unavailable",
  "status": 409,
  "code": "VEHICLE_UNAVAILABLE",
  "detail": "No Honda Activa 6G is free at Mission Street for 15–17 Jan.",
  "requestId": "req_01HX…",
  "alternatives": [ { "offerId": "…", "businessName": "…", "totalPaise": 76000 } ]
}
```

Validation errors use `422` and include `errors: [{ path: "pickupAt", message: "…" }]`. An authorisation failure on a tenant resource returns **`404`**, so the API does not reveal that the resource exists.

## 2. Authentication — `/v1/auth`

| Method | Path | Body | Notes |
|---|---|---|---|
| POST | `/auth/otp/request` | `{ phone, audience, purpose }` | Always `202`, which prevents account enumeration. Rate limited per phone, IP and device. |
| POST | `/auth/otp/verify` | `{ phone, code, audience }` | Creates the user if new (customer/owner). Sets the audience cookie. Returns `{ user, needsProfile }`. |
| POST | `/auth/password/login` | `{ email, password }` | Owners (optional) and admins. Admins next need `/auth/totp/verify`. |
| POST | `/auth/totp/verify` | `{ code }` | Marks the session `mfa_verified_at`. Required for admin routes. |
| POST | `/auth/logout` | — | Revokes the current session |
| GET | `/auth/session` | — | `{ user, audience, memberships[] }` |
| POST | `/auth/sessions/revoke-all` | — | Signs out all devices |

## 3. Public — `/v1/public` (no auth; cached)

| Method | Path | Description |
|---|---|---|
| GET | `/public/cities` | Live cities with their localities |
| GET | `/public/catalog` | Categories, brands and models used for filters |
| GET | `/public/search` | **Availability search** (below) |
| GET | `/public/offers/{offerId}` | Offer detail for a period: `?pickupAt&returnAt` |
| POST | `/public/quotes` | Signed, server-computed quote |
| GET | `/public/businesses/{slug}` | Public shop profile |
| GET | `/public/businesses/{slug}/offers` | Shop's offers (optional period for availability) |
| GET | `/public/businesses/{slug}/reviews` | Published reviews, cursor-paginated |
| POST | `/public/reports` | Report a listing or review (auth optional; rate limited) |

### `GET /v1/public/search`

| Param | Type | Required | Example |
|---|---|---|---|
| `city` | slug | one of city / lat+lng | `pondicherry` |
| `lat`, `lng`, `radiusM` | number | | `11.934, 79.835, 5000` |
| `locality` | slug | | `white-town` |
| `pickupAt`, `returnAt` | ISO datetime | ✓ | `2027-01-15T10:00:00+05:30` |
| `category` | slug[] | | `scooter,bike` |
| `brand` | slug[] | | `honda` |
| `transmission` | `manual`/`automatic` | | |
| `fuel` | enum[] | | `petrol,electric` |
| `minPricePaise`, `maxPricePaise` | int | | per-day price bounds |
| `minRating` | 1–5 | | `4` |
| `instantOnly` | bool | | |
| `delivery` | bool | | branch offers delivery |
| `sort` | `recommended`·`price_asc`·`rating_desc`·`distance_asc` | | |
| `limit`, `cursor` | | | |

**200 response**
```json
{
  "data": [{
    "offerId": "of_9b1…",
    "vehicle": { "brand": "Honda", "model": "Activa 6G", "category": "scooter",
                 "fuel": "petrol", "transmission": "automatic", "seats": 2,
                 "images": ["https://cdn.vandygo.com/…/1.webp"] },
    "business": { "slug": "sea-breeze-rentals", "name": "Sea Breeze Rentals",
                  "verified": true, "ratingAvg": 4.5, "ratingCount": 132 },
    "branch": { "name": "Mission Street", "locality": "Heritage Town",
                "distanceM": 850, "deliveryAvailable": true },
    "pricing": { "totalPaise": 80000, "perDayPaise": 40000, "depositPaise": 100000,
                 "includedKmPerDay": 120, "extraKmPaise": 300 },
    "availableUnits": 3,
    "instantBooking": true,
    "cancellationSummary": "Free cancellation until 24h before pickup"
  }],
  "nextCursor": "eyJzIjo…",
  "meta": { "period": { "pickupAt": "…", "returnAt": "…" }, "rankingVersion": "r1" }
}
```

### `POST /v1/public/quotes`

```json
// request
{ "offerId": "of_9b1…", "pickupAt": "2027-01-15T10:00:00+05:30",
  "returnAt": "2027-01-17T10:00:00+05:30", "delivery": { "address": "…", "lat": 11.93, "lng": 79.83 } }
// 200
{ "quoteId": "qt_…", "expiresAt": "2027-01-10T08:20:00Z",
  "lines": [ { "kind": "rental", "description": "2 days × ₹400", "amountPaise": 80000 },
             { "kind": "delivery", "description": "Delivery to hotel", "amountPaise": 10000 } ],
  "rentalTotalPaise": 80000, "grandTotalPaise": 90000, "depositPaise": 100000,
  "terms": { "includedKm": 240, "extraKmPaise": 300, "lateFeePerHourPaise": 5000,
             "fuelPolicy": "same_to_same", "cancellation": [ { "hoursBeforePickup": 24, "refundPct": 100 },
                                                              { "hoursBeforePickup": 0, "refundPct": 50 } ] },
  "bookingMode": "request", "ownerRespondsWithinMinutes": 60,
  "documentsRequired": ["driving_licence_front", "driving_licence_back"] }
```

## 4. Customer — `/v1/me` (audience = customer)

| Method | Path | Description |
|---|---|---|
| GET / PATCH | `/me/profile` | Profile, DOB, emergency contact, licence classes |
| POST | `/me/uploads` | Presigned PUT for a KYC document → `{ uploadUrl, storageKey, expiresAt }` |
| POST | `/me/documents` | Register an uploaded document `{ docType, storageKey, sha256 }` |
| GET | `/me/documents` | Own documents with review status (short-lived view URLs) |
| POST | `/me/bookings` | **Create a booking** `{ quoteId, customerNote?, acceptTerms: true }` + `Idempotency-Key` |
| GET | `/me/bookings` | `?group=upcoming|pending|active|completed|cancelled` |
| GET | `/me/bookings/{id}` | Detail: charges, status history, shop contact (after confirmation), vehicle plate (after confirmation) |
| POST | `/me/bookings/{id}/cancel` | `{ reason }` → returns the refund computation |
| GET | `/me/bookings/{id}/cancellation-preview` | What the customer would be refunded right now |
| POST | `/me/bookings/{id}/review` | `{ rating, vehicleRating?, serviceRating?, body? }` |
| GET | `/me/notifications` · POST `/me/notifications/read` | Inbox |
| DELETE | `/me/account` | Deletion request (see the retention rules) |

**`POST /me/bookings` → 201**
```json
{ "id": "bk_…", "code": "VG-7K3M9Q", "status": "pending_owner",
  "respondBy": "2027-01-10T09:10:00Z", "grandTotalPaise": 90000, "depositPaise": 100000 }
```

## 5. Owner — `/v1/owner` (audience = owner)

Everything below is under `/v1/owner/businesses/{businessId}` unless noted. Required permissions are shown in brackets.

| Method | Path | Description |
|---|---|---|
| POST | `/v1/owner/businesses` | Create a business (the caller becomes `owner`) |
| GET | `/v1/owner/businesses` | Businesses the caller belongs to |
| GET / PATCH | `` (root) | Business profile [business.edit] |
| POST | `/submit` | Submit for verification → `{ missing: [] }` or `202` |
| GET | `/verification` | Status, checklist, admin notes |
| POST | `/uploads` | Presigned PUT (business docs, vehicle images or docs, inspection photos) |
| CRUD | `/documents` | Business documents [business.edit] |
| CRUD | `/branches`, `/branches/{id}/hours`, `/branches/{id}/closures` | [branches.manage] |
| CRUD | `/rental-policies` | [pricing.manage] |
| CRUD | `/rate-plans`, `/rate-plans/{id}/rules` | [pricing.manage] |
| POST | `/rate-plans/{id}/preview` | Price preview for an arbitrary period |
| CRUD | `/vehicles` (archive = `POST /vehicles/{id}/archive`) | [fleet.manage] |
| CRUD | `/vehicles/{id}/images`, `/vehicles/{id}/documents` | [fleet.manage] |
| GET | `/calendar?from&to&branchId` | Units × occupancies (Gantt data) [bookings.view] |
| POST | `/vehicles/{id}/blocks` | Manual or maintenance block `{ from, to, kind, note }` [fleet.manage] |
| DELETE | `/vehicles/{id}/blocks/{occupancyId}` | Release a block |
| GET | `/bookings?status&from&to&q` | List [bookings.view] |
| POST | `/bookings` | Walk-in or phone booking `{ customer: {name, phone} | {userId}, vehicleId|offer, period, … }` [bookings.create] |
| GET | `/bookings/{id}` | Detail incl. customer contact and KYC status |
| POST | `/bookings/{id}/accept` | [bookings.accept] |
| POST | `/bookings/{id}/reject` | `{ reasonCode, message? }` [bookings.accept] |
| POST | `/bookings/{id}/cancel` | `{ reason }` [bookings.cancel] |
| POST | `/bookings/{id}/reassign` | `{ vehicleId }` [bookings.manage] |
| POST | `/bookings/{id}/extend` | `{ newReturnAt }` [bookings.manage] |
| POST | `/bookings/{id}/pickup` | Inspection + deposit + payments [bookings.operate] |
| POST | `/bookings/{id}/return` | Inspection + post-rental charges + settlement [bookings.operate] |
| GET | `/bookings/{id}/settlement-preview` | Preview of charges and refundable deposit |
| POST | `/bookings/{id}/no-show` | After the grace period [bookings.operate] |
| GET | `/bookings/{id}/customer-documents/{docId}/url` | 5-min signed URL, audited [customers.kyc.view] |
| POST | `/bookings/{id}/payments` | Record an offline payment [payments.record] |
| POST | `/bookings/{id}/refunds` | Record a refund [payments.record] |
| GET | `/customers`, `/customers/{id}` | Business customers, history, notes [customers.view] |
| PATCH | `/customers/{id}` | Notes, block [customers.manage] |
| CRUD | `/maintenance` | [fleet.manage] (P2) |
| GET | `/analytics/overview?from&to` | KPIs [analytics.view] |
| GET | `/commissions`, `/invoices` | Platform charges [billing.view] |
| CRUD | `/members` (invite, role, remove) | [members.manage] (P2) |
| POST | `/reviews/{id}/reply` | Owner reply [reviews.reply] |

**`POST …/bookings/{id}/return` request**
```json
{
  "odometerKm": 12890, "fuelLevelPct": 40, "conditionNotes": "Scratch on left panel",
  "photoKeys": ["insp/…/r1.webp"],
  "extraCharges": [ { "kind": "fuel", "description": "Fuel shortfall", "amountPaise": 15000 },
                    { "kind": "damage", "description": "Left panel scratch", "amountPaise": 50000,
                      "evidenceKeys": ["insp/…/d1.webp"] } ],
  "payments": [ { "purpose": "additional_charges", "method": "upi_direct", "amountPaise": 30000, "reference": "UPI 4012…" } ],
  "depositRefund": { "method": "cash", "amountPaise": 50000 },
  "actualReturnAt": "2027-01-17T11:20:00+05:30"
}
```
The response has the settlement summary with computed extra-km and late-fee lines. The server **computes** those two lines itself. Clients can add only the `fuel`, `damage`, `cleaning` and `other` kinds.

### Owner permission matrix

| Permission | owner | manager | front_desk | mechanic | accountant |
|---|---|---|---|---|---|
| business.edit, members.manage, billing.view | ✅ | — | — | — | billing.view |
| branches.manage, pricing.manage | ✅ | ✅ | — | — | — |
| fleet.manage | ✅ | ✅ | — | ✅ (blocks, maintenance) | — |
| bookings.view / create / operate | ✅ | ✅ | ✅ | view | view |
| bookings.accept / cancel / manage | ✅ | ✅ | ✅ accept | — | — |
| customers.view / manage | ✅ | ✅ | ✅ view | — | view |
| customers.kyc.view | ✅ | ✅ | ✅ (eligible window only) | — | — |
| payments.record | ✅ | ✅ | ✅ | — | ✅ |
| analytics.view | ✅ | ✅ | — | — | ✅ |
| reviews.reply | ✅ | ✅ | — | — | — |

## 6. Admin — `https://admin-api.vandygo.com/v1/admin` (audience = admin, MFA verified)

| Method | Path | Role |
|---|---|---|
| GET | `/admin/overview` | all |
| GET | `/admin/businesses?status=` | all |
| GET | `/admin/businesses/{id}` (incl. documents via signed URLs) | operations+ |
| POST | `/admin/businesses/{id}/review` `{ decision, checklist, reason }` | operations, super_admin |
| POST | `/admin/businesses/{id}/suspend` `{ reason, bookingsPolicy: "honour"|"cancel" }` · `/reinstate` | operations, super_admin |
| GET/PATCH | `/admin/vehicles?moderation=pending` · `/admin/vehicles/{id}/moderate` | operations |
| GET | `/admin/bookings?…` · `/admin/bookings/{id}` | all |
| POST | `/admin/bookings/{id}/cancel` `{ reason }` | operations, super_admin |
| GET/PATCH | `/admin/customers`, `/admin/customers/{id}/suspend` | support+ |
| GET/POST | `/admin/customer-documents/{id}/review` | support+ (if platform KYC review is enabled) |
| GET/PATCH | `/admin/reports` (moderation queue) | support+ |
| GET/PATCH | `/admin/reviews/{id}` (hide/remove) | support+ |
| CRUD | `/admin/disputes`, `/admin/disputes/{id}/messages` | support+ |
| CRUD | `/admin/catalog/cities|localities|categories|brands|models` | operations+ |
| CRUD | `/admin/commission-plans`, `/admin/businesses/{id}/commission` | finance, super_admin |
| GET | `/admin/commissions`, `/admin/invoices` · POST `/admin/invoices/generate` | finance |
| GET/PATCH | `/admin/settings` | super_admin |
| GET | `/admin/audit-logs` | super_admin |
| GET | `/admin/analytics/*` | all |

Every mutating admin request **requires a `reason`** field, which is written to `audit_logs`.

## 7. Webhooks — `/v1/webhooks`

| Path | Verification | Processing |
|---|---|---|
| `POST /webhooks/razorpay` | HMAC-SHA256 of the **raw body** with the webhook secret (`X-Razorpay-Signature`), constant-time compare | Insert into `gateway_events` (unique event id) → `200` immediately → a `vg.jobs` job processes it idempotently |
| `POST /webhooks/cashfree` | Signature + timestamp headers per Cashfree docs. Reject if the timestamp skew is over 5 min. | Same |
| `POST /webhooks/whatsapp` | `X-Hub-Signature-256` with the app secret. `GET` verification handshake with the verify token. | Delivery status updates |

Webhook handlers never trust payload amounts on their own. They **fetch the payment from the gateway API** and compare it with our order before confirming.

## 8. Example: booking happy path (cURL)

```bash
# 1. Search
curl "https://api.vandygo.com/v1/public/search?city=pondicherry&pickupAt=2027-01-15T10:00:00%2B05:30&returnAt=2027-01-17T10:00:00%2B05:30&category=scooter&sort=price_asc"

# 2. Quote
curl -X POST https://api.vandygo.com/v1/public/quotes -H 'Content-Type: application/json' \
  -d '{"offerId":"of_9b1","pickupAt":"2027-01-15T10:00:00+05:30","returnAt":"2027-01-17T10:00:00+05:30"}'

# 3. Book (customer session cookie)
curl -X POST https://api.vandygo.com/v1/me/bookings -b 'vg_c=…' \
  -H 'X-VG-Client: customer' -H "Idempotency-Key: $(uuidgen)" -H 'Content-Type: application/json' \
  -d '{"quoteId":"qt_123","acceptTerms":true}'

# 4. Owner accepts (owner session cookie)
curl -X POST https://api.vandygo.com/v1/owner/businesses/biz_1/bookings/bk_1/accept -b 'vg_o=…' \
  -H 'X-VG-Client: owner' -H "Idempotency-Key: $(uuidgen)"
```

## Note: rental permit fields (decision D2)

`rentalPermit { status, validUntil, verifiedAt }` and `vehicle.registrationType` appear **only** in `/v1/admin/*` responses and in the owner's own `/v1/owner/businesses/{businessId}` settings and onboarding responses. Public and `/v1/me` payloads never contain them. A contract test (T-API-PERMIT) checks every public response schema for these keys.
