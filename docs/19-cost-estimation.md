# 19 — Cost Estimation

> Prices are **indicative list prices**, to be verified when you sign up, since providers change pricing. The exchange rate assumed is **₹88 = US$1**. GST (18%) on foreign SaaS invoices may apply under reverse charge or be added by the provider. Confirm with a CA.

---

## 1. Monthly infrastructure: pilot (production), Vercel + Supabase (D6)

| Item | Choice | Est. USD/mo | Est. ₹/mo | Notes |
|---|---|---|---|---|
| Frontends + API | Vercel Pro, 1 seat, 6 projects | 20 | 1,760 | Hobby is non-commercial only and limits crons to daily runs. Pro includes usage allowances that pilot traffic should stay within. |
| Database + storage (prod) | Supabase Pro, Micro compute, Mumbai | 25 | 2,200 | $25 plan includes $10 compute credit, which covers one Micro instance. Includes daily backups (7 days) and 100 GB storage (verify current quotas). |
| Staging project | Supabase Micro in the same Pro org | ~10 | ~880 | Or a free-tier org during development, which auto-pauses when idle |
| Email | Amazon SES | < 1 | < 90 | |
| Off-site backup storage | Any S3-compatible bucket, ~5 GB | < 1 | < 90 | |
| DNS | Vercel DNS or Cloudflare Free | 0 | 0 | |
| Error tracking / uptime / CI | Sentry Developer, UptimeRobot, GitHub Actions free tiers | 0 | 0 | |
| Maps | MapLibre + free tile tier | 0 | 0 | Watch the tile quota |
| Domain | `vandygo.com` (+ `.in` if available) | ~2 | ~150 | `.com` quoted at ~$17 first year (2026-12-03) |
| **Infrastructure subtotal** | | **≈ 57–59** | **≈ ₹5,000–5,200** | |

**During development (M0–M6):** Supabase free tier for dev and staging plus Vercel Pro (1 seat) is about **₹1,800 a month**. Upgrade Supabase production to Pro before the pilot (M7). The free tier pauses idle projects and has no backups, so it is fine for development but not for real users.

### Usage-based communications

| Item | Unit cost (indicative; verify) | Pilot volume/mo | Est. ₹/mo |
|---|---|---|---|
| SMS OTP + transactional (MSG91) | ~₹0.20–0.30 per SMS | 1,500 SMS | ₹300–450 |
| DLT registration | One-time fee charged by the operator portal (varies) | — | One-time |
| WhatsApp Business (P2) | Per-conversation/template pricing set by Meta for India (check the current rate card) | 500 owner notifications | ~₹100–500 |

**Pilot total ≈ ₹5,400–5,800 a month** (~US$63), plus one-time setup costs.

## 2. One-time and annual costs

| Item | Est. ₹ | Notes |
|---|---|---|
| Legal review: terms, privacy notice, owner agreement | 15,000–40,000 | Local advocate. Varies widely. |
| CA consultation (GST/TCS/TDS structure) | 5,000–15,000 | Before P2 payments |
| Trademark filing (one class) | ~4,500–9,000 government fee + attorney | Check the current IP India fee schedule |
| Company/entity setup (if not yet done) | Varies | A proprietorship is cheapest. An LLP or Pvt Ltd if raising money. |
| Printed QR standees / flyers for pilot shops | 5,000 | Customer acquisition at the shops |
| Apple/Google developer accounts | 0 | Not needed (PWA) |

## 3. Scaling projection

| Stage | Monthly bookings | Infra changes | Est. ₹/mo |
|---|---|---|---|
| Pilot | < 200 | As above | ~5,500 |
| Pondicherry at scale | ~2,000 | Supabase Small compute, PITR add-on if needed, WhatsApp, Vercel usage overage | ~10,000–15,000 |
| 3–5 cities | ~15,000 | Supabase Medium + read replica, PITR, Sentry Team, more Vercel seats | ~30,000–45,000 |

Infrastructure remains a small fraction of revenue at every stage: at 8% commission on an average ₹1,200 booking (₹96), 2,000 bookings a month yields about ₹1.9 lakh gross commission against about ₹12,000 of infrastructure.

## 4. Cost controls

- Billing alerts on every provider: Vercel Spend Management (set a hard cap), the Supabase spend cap, and AWS Budgets for SES.
- SMS spend alerts plus the OTP abuse controls ([07 §2](07-authentication-and-security.md#2-authentication)). SMS pumping is the most likely surprise bill.
- Image size limits plus WebP re-encoding keep storage and egress low.
- Avoid paid add-ons (managed Redis, search clusters, observability suites) until the revisit triggers in [03 §5.4](03-application-architecture.md#54-why-not-redis-kafka-or-microservices-explicit-justification).

## 5. Payment gateway costs (P2)

Gateways charge an MDR per transaction plus custom pricing for split/marketplace features. UPI MDR rules differ from cards, so check the current regime. Neither Razorpay Route nor Cashfree Easy Split publishes a fixed split rate. Request written quotes from both ([13](13-payment-and-commission-system.md)). Model the effective cost per booking as `MDR% × amount + split fee`, and decide whether it is absorbed by VandyGo, passed to owners, or both.

## Sources (checked 2026-12-03)

- Supabase pricing (Pro $25/org/month, $10 compute credits): <https://supabase.com/pricing>, <https://supabase.com/docs/guides/platform/manage-your-usage/compute>
- Vercel Hobby is non-commercial only: <https://vercel.com/docs/limits/fair-use-guidelines>. Cron frequency by plan: <https://vercel.com/docs/cron-jobs/usage-and-pricing>
