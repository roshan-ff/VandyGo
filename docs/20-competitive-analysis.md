# 20 — Competitive Analysis

**Research date:** 2026-12-03. Sources are cited inline. Where a figure could **not** be verified from a current public source, it is marked *unverified* or *unknown*, and is listed as a question for validation. No competitor data has been estimated or invented.

---

## 1. Landscape map

| Type | Examples | Model |
|---|---|---|
| **Indian fleet / franchise two-wheeler rental** | Royal Brothers, ONN Bikes, Bounce, Yulu, Drivezy, GoBikes | Own or managed fleets, franchises, investor-funded vehicles |
| **Indian car sharing (peer-to-peer / host)** | Zoomcar | Hosts list private cars; platform takes a fee |
| **Local / regional rental sites (Pondicherry)** | GoWheelo, Sukuto, Gearz Vehicle, Bikerzz | Single operator or small aggregator websites with online booking |
| **Travel experience marketplaces** | Thrillophilia | Rentals listed as "experiences" among tours |
| **International P2P marketplaces** | Turo, Getaround | Host share of trip price; protection plans |
| **Rental management software** | TSD Rental, Rent Centric, RentSyst, Rently, Booqable | SaaS for single operators (fleet, bookings, billing) |

A Frost & Sullivan piece lists Bounce Daily, Yulu, ONN Bikes, Drivezy, Royal Brothers, Faebikes and GoBikes among the organised platforms in India's two-wheeler rental market.[^frost] One market report projects the Indian rental two-wheeler market growing from about USD 380 million (2025) to USD 1,011 million (2032). This is a single vendor's estimate and should be treated as indicative.[^ken]

## 2. Competitor profiles

### 2.1 Royal Brothers (India, two-wheeler rental)
- **Model:** a self-ride bike and scooter rental company with a franchise network. It claims presence in 40+ cities, partly through franchising.[^rb-about] It runs an "Earn with us" programme where investors fund bikes with a **70:30 revenue share (investor:Royal Brothers)**, with Royal Brothers handling purchase, registration and insurance claims. The page notes a "new chapter" from April 2025, so the terms may have changed.[^rb-earn]
- **Recent activity:** in March 2026, a partnership with Suzuki Motorcycle India for e-ACCESS rentals and subscriptions.[^rb-suzuki] Reported FY25 revenue of ₹46.2 crore (headline from Indian Startup Times; *figures not independently verified*).[^rb-rev]
- **Strengths:** brand, scale, app, standardised fleet, subscriptions.
- **Weaknesses / gap for VandyGo:** it does not aggregate independent local shops. Customers see only Royal Brothers inventory.
- **Pondicherry presence:** *unknown*. Check during validation.

### 2.2 ONN Bikes, Bounce, Yulu, Drivezy
- Named as organised two-wheeler rental platforms.[^frost] Commission and fee structures were **not found** in current public sources and are *unknown*. They operate their own or managed fleets rather than open marketplaces for independent shops.
- **Gap:** same as Royal Brothers. They are competitors for customers, but not for shop owners.

### 2.3 Zoomcar (India, car-sharing marketplace)
- **Model:** hosts share private cars on the platform. A 2017 report said Zoomcar kept **25%** of revenue as commission when shifting to peer-to-peer.[^zc-2017] The **current** facilitation fee is defined as a percentage in Zoomcar's fee policy; the exact current rate was *not found* in public sources.[^zc-fee]
- **Scale:** reported host earnings of ₹113 crore in 2024[^zc-2024], and CY2025 host payouts of about US$12.8 million across 18,800 active earning hosts.[^zc-2025]
- **Relevance:** the closest Indian analogue to a marketplace model, but for **private cars and individual hosts**, not two-wheeler rental shops.

### 2.4 Local Pondicherry players
| Player | What we found | Source |
|---|---|---|
| GoWheelo | Online bike and scooter rentals with an app. Deposits around ₹1,000 for standard scooters, ₹3/km beyond the limit, fuel excluded. | [^gowheelo] |
| Sukuto | App for online/offline orders; fleet from Activa to Royal Enfield | [^sukuto] |
| Gearz Vehicle | Online booking with a small upfront fee; advertises discounts | [^gearz] |
| Bikerzz | Search-choose-ride booking for bikes and e-scooters | [^bikerzz] |
| Thrillophilia | Lists scooter and bike rentals with online booking; refundable deposit; helmet included; minimum age 18 | [^thrill] |
| Offline shops (e.g. near Mission Street, Auroville) | Discovered via travel guides and Google Maps; WhatsApp/phone booking | [^holidify] |

Travel guides note inconsistent pricing (from about ₹350–₹500/day for a 110 cc scooter on one aggregator, to ~₹900/day on a Thrillophilia listing) and that some operators will not change drop-off location or timing after confirmation.[^holidify][^bino] **This is exactly the comparison and transparency problem VandyGo addresses.**

### 2.5 International marketplaces
- **Turo:** the host share depends on the protection plan. In the US, hosts earn 70%, 80% or 90% of the trip price depending on the plan; in Australia the tiers are 65/75/85%.[^turo-us][^turo-au] The platform's effective take, including protection, is therefore 10–35%.
- **Getaround:** an older comparison mentions a $99 device setup fee plus a monthly fee per car (*may be outdated*).[^gbr]
- **Lessons:** (1) take rates are bundled with insurance or protection, which VandyGo will not offer at launch; (2) the host-share framing ("you keep 92%") is easy for owners to understand; (3) trust features (verified IDs, photos at pickup and return, dispute handling) are core product, not add-ons.

### 2.6 Rental management software
| Product | Pricing found | Source |
|---|---|---|
| TSD Rental | Pricing on request; per-feature model | [^tsd] |
| Rent Centric | Starting at $995 (per-feature) per Capterra | [^rc] |
| RentSyst | $3/user/month (Capterra) or €3/vehicle/month (SourceForge); **sources conflict on the unit** | [^rs1][^rs2] |
| Rently | $5/vehicle/month starting price (Capterra) | [^rently] |
| Booqable | Highly rated (Capterra India 4.8/5); pricing not captured | [^booq] |

No INR-native pricing was found for these tools. **Gap:** they are built for car-rental companies in the US and EU, priced in USD, and have no marketplace demand attached. Pondicherry shop owners are unlikely to pay USD SaaS fees. (Owner interview question 22 in [21](21-customer-validation-plan.md#3-owner-interview-script-3045-min).)

## 3. Comparison matrix

| Dimension | Fleet chains (Royal Brothers etc.) | Zoomcar | Local sites (GoWheelo etc.) | Turo | Rental SaaS | **VandyGo** |
|---|---|---|---|---|---|---|
| Multi-shop comparison | ❌ | ⚠️ (hosts, cars only) | ❌ / limited | ✅ | ❌ | ✅ |
| Independent shops can join | ⚠️ franchise only | ❌ (individual hosts) | ❌ | ✅ hosts | n/a | ✅ |
| Real-time availability | ✅ | ✅ | ⚠️ varies | ✅ | ✅ (single operator) | ✅ (DB-guaranteed) |
| Deposit shown up front | ⚠️ varies | n/a | ⚠️ varies | n/a | n/a | ✅ always |
| Owner operations tool | n/a | Host app | ❌ | Host app | ✅ | ✅ (free) |
| Walk-in bookings in the same calendar | n/a | ❌ | ❌ | ❌ | ✅ | ✅ |
| Local language / on-ground onboarding | ⚠️ | ⚠️ | ✅ | ❌ | ❌ | ✅ (plan) |
| Owner cost | Franchise fees / revenue share (70:30 investor) | Facilitation fee (25% in 2017; current *unknown*) | n/a | 10–35% (incl. protection) | USD SaaS fees | Free pilot → 8% capped, marketplace bookings only |

## 4. Where VandyGo can realistically win in Pondicherry

1. **Hyperlocal supply aggregation.** Fleet chains cannot list the dozens of independent shops around Mission Street, White Town, the bus stand and Auroville. VandyGo can, if onboarding is done **in person**.
2. **Transparency as the product.** Total price, deposit, km limits, fuel policy and cancellation terms side by side. Guides show customers struggle with exactly this.[^holidify]
3. **An operations tool owners actually use.** A free calendar plus walk-in recording keeps availability accurate. Global rental SaaS is priced in USD and built for car fleets.
4. **Low, results-based fees.** Free during the pilot, then a capped commission on marketplace bookings only, with walk-ins free forever.
5. **Trust layer:** verified shops, pickup and return photo records, structured deposit settlement, and real reviews from completed rentals only.

**Main competitive threats:** (a) chains entering Pondicherry with aggressive pricing; (b) owners preferring WhatsApp and not updating availability; (c) Google Maps and WhatsApp being "good enough"; (d) customers taking repeat bookings off-platform.

## 5. Open questions (feed into validation)

- How many rental shops operate in Pondicherry and Auroville, and how many vehicles do they have? (*unknown*)
- What share use commercial (yellow-plate) registration and permits? (*unknown*, critical for MR-01)
- Do chains (Royal Brothers, ONN, etc.) operate locally, and at what prices? (*unknown*)
- Which local shops already use any software or aggregator? What do they pay? (*unknown*)

[^frost]: Frost & Sullivan, India two-wheeler rental market: <https://www.frost.com/growth-opportunity-news/mobility-automotive-transportation/powertrain-electric-vehicles/electrification-and-technology-integration-to-anchor-the-evolution-of-indias-two-wheeler-rental-market-from-fragmented-growth-to-organized-expansion/>
[^ken]: Ken Research, India Rental Two-Wheeler Market 2026–2032: <https://www.kenresearch.com/industry-reports/india-rental-two-wheeler-market.md>
[^rb-about]: Royal Brothers, About: <https://www.royalbrothers.com/about>
[^rb-earn]: Royal Brothers, Earn with us: <https://royalbrothers.com/earn-with-us>
[^rb-suzuki]: Angel One news (Hindi), Suzuki × Royal Brothers partnership: <https://www.angelone.in/news/hindi/market-updates/suzuki-motorcycle-india-teams-up-with-royal-brothers-for-two-wheeler-rentals-and-subscriptions>
[^rb-rev]: Indian Startup Times, Royal Brothers deep dive: <https://www.indianstartuptimes.com/?p=27262>
[^zc-2017]: Auto Rental News, Zoomcar to switch exclusively to peer-to-peer: <https://www.autorentalnews.com/news/zoomcar-to-switch-exclusively-to-peer-to-peer>
[^zc-fee]: Zoomcar policy, Facilitation fee: <https://policy.zoomcar.com/support/solutions/articles/16000146862-facilitation-fee-damage-protection-fee-fixed-payout-and-lease-rental>
[^zc-2024]: Analytics Insight press release, hosts earn ₹113 crore in 2024: <https://www.analyticsinsight.net/press-release/indias-car-hosts-earn-113-crore-on-zoomcar-in-2024-as-micro-entrepreneurship-scales-nationwide>
[^zc-2025]: Stock Titan, Zoomcar CY2025 host payouts: <https://www.stocktitan.net/news/ZCAR/zoomcar-reports-cy-2025-host-payouts-of-12-8m-with-56-5-of-earnings-7nolo54aqkz5.html>
[^gowheelo]: GoWheelo Pondicherry: <https://gowheelo.com/in/pondicherry/bike-rentals>
[^sukuto]: Sukuto Pondicherry: <https://sukuto.com/pondicherry/bike-rentals>
[^gearz]: Gearz Vehicle: <https://gearzvehicle.com/bike-on-rent-in-pondicherry>
[^bikerzz]: Bikerzz: <https://www.bikerzz.in.indiagri.in/bike-on-rent/pondicherry>
[^thrill]: Thrillophilia scooty rental Pondicherry: <https://thrillophilia.com/tours/rent-a-scooty-in-pondicherry>
[^holidify]: Holidify, Bike on rent in Pondicherry: <https://www.holidify.com/pages/bike-on-rent-in-pondicherry-467.html>
[^bino]: Bino, Chennai to Pondicherry two-wheeler rental: <https://bino.bot/find/chennai-to-pondicherry-two-wheeler-rental>
[^turo-us]: Turo help, Earnings plans (US hosts): <https://help.turo.com/en_us/earnings-plans-in-brief-us-hosts-ryy_U4gE9.md>
[^turo-au]: Turo help, Earnings plans (AU hosts): <https://help.turo.com/en_us/earnings-plans-au-hosts-rkPsWGdHi.md>
[^gbr]: GOBankingRates, Getaround vs Turo: <https://www.gobankingrates.com/?p=1382956>
[^tsd]: Capterra, TSD Rental: <https://www.capterra.com/p/92381/TSD-RENTAL/>
[^rc]: Capterra India, Rent Centric: <https://www.capterra.in/software/92382/rent-centric>
[^rs1]: Capterra India, RentSyst: <https://www.capterra.in/software/192757/rentsyst>
[^rs2]: SourceForge, rental software India: <https://sourceforge.net/software/rental/india/>
[^rently]: Capterra India, Rently: <https://www.capterra.in/software/194236/rently>
[^booq]: Capterra India, car rental software directory: <https://www.capterra.in/directory/30534/car-rental/software>
