# 14 — UI/UX Specification

One brand system across three applications with different jobs:

| App | Personality | Density | Primary device |
|---|---|---|---|
| Customer | Warm, coastal, trustworthy, "holiday-ready" | Airy | Phone |
| Owner | Calm, efficient, "my shop's control room" | Medium | Phone at the counter + laptop |
| Admin | Neutral, utilitarian | Dense | Laptop |

All three share tokens and components from `packages/ui` (Tailwind v4 + shadcn/ui). Each app sets its own **density** and **accent usage**.

---

## 1. Brand foundations

### 1.1 Colour tokens

Semantic tokens only. Components never reference raw hex values. Values are a starting proposal; verify contrast with a checker during implementation.

| Token | Light | Dark | Use |
|---|---|---|---|
| `--brand` | `#0E7C86` (deep teal, "Bay of Bengal") | `#3FB8C2` | Primary actions, links, selected |
| `--brand-foreground` | `#FFFFFF` | `#04262A` | Text on brand |
| `--accent` | `#F2A93B` (marigold, Pondicherry yellow walls) | `#F5B95C` | Highlights, "best value", badges. Never for body text on white. |
| `--background` | `#FBFAF7` (warm off-white) | `#0F1416` | Page |
| `--surface` | `#FFFFFF` | `#161D20` | Cards, sheets |
| `--muted` | `#F1EFEA` | `#1E272B` | Secondary surfaces |
| `--foreground` | `#14201F` | `#E6EEEE` | Body text |
| `--muted-foreground` | `#5B6B6A` | `#9AAEAE` | Secondary text |
| `--border` | `#E3E0D8` | `#2A3539` | Dividers |
| `--success` | `#1E8E4E` | `#4CC47E` | Confirmed, verified, available |
| `--warning` | `#B76E00` | `#E6A23C` | Pending, expiring |
| `--danger` | `#C2362B` | `#F0675C` | Errors, rejected, overdue |
| `--info` | `#2F6FD6` | `#6FA0F0` | Informational |

Booking status colours are consistent everywhere: pending = warning, confirmed = success, active = brand, completed = muted, cancelled/rejected/expired = danger (outline style, so terminal states do not shout).

### 1.2 Typography

- Typeface: **Inter** (UI) with **Noto Sans Tamil** as the fallback for Tamil. Both are open licence and self-hosted via `next/font`.
- Scale (rem): 0.75 · 0.875 · 1 · 1.125 · 1.25 · 1.5 · 1.875 · 2.25. Body 1 rem (16 px) on mobile. Never below 14 px for content.
- Numbers: `font-variant-numeric: tabular-nums` in tables, prices and the calendar.
- Currency formatting: `Intl.NumberFormat('en-IN', { style: 'currency', currency: 'INR', maximumFractionDigits: 0 })` → **₹1,00,000**.

### 1.3 Spacing, radius, elevation

4-px base grid. Radius: 6 px (inputs), 10 px (cards), 16 px (sheets), full (chips). Two elevation levels: cards use a border with no shadow in light mode, and sheets and popovers use a soft shadow. Dark mode uses surface steps instead of shadows.

### 1.4 Iconography and imagery

Lucide icons (shadcn default), 1.5 px stroke. Vehicle photos at a 4:3 ratio with a consistent crop. Owners get in-app photo guidance (daylight, full vehicle, plain background). No stock photos of vehicles that are not real listings.

### 1.5 Voice

Plain, specific and honest. Say "Refundable deposit ₹1,000, paid at the shop", not "Security amount applicable". Use times and names, not system states: "Sea Breeze will reply by 2:30 pm". No fake scarcity and no dark patterns.

## 2. Theming

- Light and dark themes via the `class` strategy (`next-themes`). The default follows the system, with a toggle in settings. The owner app remembers the choice per device, since counter screens are often in bright sunlight, where the light theme is the default recommendation.
- All tokens are defined as CSS variables in `packages/ui/styles/tokens.css`. The Tailwind theme maps to the variables.

## 3. Core components (`packages/ui`)

| Component | Notes |
|---|---|
| `Button` | Variants: primary, secondary, outline, ghost, destructive. Sizes sm/md/lg. Min height 44 px on touch. `loading` state disables and shows a spinner, preventing double submits. |
| `Price` | Takes paise and renders ₹ with `en-IN` grouping. Optional "/day" suffix and strikethrough. |
| `PriceBreakdown` | Line items from the quote, total, deposit separated by a divider |
| `StatusBadge` | Booking, business, document and moderation statuses mapped to colours and icons |
| `OfferCard` | Customer result card (photo, model, shop, rating, total, per-day, deposit, km, badges, compare checkbox) |
| `CompareTable` | Sticky first column, highlight-best per row, horizontal scroll on mobile |
| `DateRangePicker` | IST, 30-min time steps, disabled past dates. Accessible on mobile (native time inputs as fallback). |
| `AvailabilityCalendar` | Gantt rows × days, virtualised for 100+ units, bar states as in [10 §5](10-owner-app-specification.md#5-calendar) |
| `Countdown` | Live "respond in 42 min". Turns warning below 15 min and danger below 5 min. |
| `PhotoCapture` | Camera capture, client compression (to about 1600 px WebP), upload progress, retry |
| `DocumentViewer` | Signed-URL image/PDF viewer with watermark overlay (owner/admin) |
| `FuelGauge` | Slider 0–100% with E/¼/½/¾/F ticks |
| `EmptyState` | Icon, title, explanation, a primary action |
| `ErrorState` | What happened, what to do, retry, request id for support |
| `DataTable` | TanStack Table: sort, filter, column visibility, CSV export (admin) |
| `KpiTile` | Value, delta, sparkline (owner/admin) |
| `Stepper` | Onboarding checklist, pickup/return wizards |

## 4. State patterns

Every data view handles all of these states explicitly:

| State | Pattern |
|---|---|
| Loading (first) | Skeletons that match the final layout. Never a blank page. Never a full-page spinner after the first paint. |
| Loading (refresh) | Keep stale data, show a subtle top progress bar |
| Empty | `EmptyState` with the next action ("Add your first vehicle") |
| Partial (some data failed) | Inline error in the failing section only |
| Error | `ErrorState` + retry + request id. 404 vs 403 vs 500 messaging. |
| Offline | Banner "You're offline, changes will not be saved". Disable mutations. The cached booking detail stays readable. |
| Optimistic | **Not** used for booking creation, acceptance or payments, where the server is the source of truth. Used for low-risk actions (mark notification read, toggle a filter). |
| Conflict (409) | A specific explanation plus the resolution action (alternatives, reassign, re-quote) |

## 5. Layouts

**Customer:** a single column on mobile with a sticky bottom CTA on offer and checkout pages. On desktop, results show a list with the map on the right at 40% width.

**Owner:** a sidebar (collapsible) plus a content area with a max width of 1280 px. On mobile, bottom tabs: Today · Bookings · Calendar · Vehicles · More. The "+ New booking" floating button is always reachable.

**Admin:** a fixed sidebar and full-width tables, split view for reviews (detail and documents), and keyboard shortcuts (`j/k` next/previous in queues, `a` approve, `r` request changes).

## 6. Responsive breakpoints

`sm 640` · `md 768` · `lg 1024` · `xl 1280`. The customer app is designed at 360 px first. The owner app is tested at 360 px (phone), 768 px (tablet at the counter) and 1280 px.

## 7. Accessibility (WCAG 2.2 AA)

- Contrast 4.5:1 for text and 3:1 for UI components and focus indicators. A visible focus ring using `--brand`.
- Status is never conveyed by colour alone: badges include an icon and a text label.
- Forms: labels always visible (no placeholder-only), errors linked through `aria-describedby`, and an error summary on submit.
- Calendar and countdown: ARIA live regions announce only significant changes (for example, a new request arriving).
- `prefers-reduced-motion` respected.
- Target size of at least 24×24 CSS px (AA), and 44 px for primary mobile actions.

## 8. Design deliverables before build

1. Figma (or Penpot) token library mirroring §1.
2. Customer flows: search → results → compare → offer → checkout → confirmation / pending → booking detail.
3. Owner flows: onboarding checklist, Today, booking request accept/reject, walk-in booking, pickup wizard, return wizard, calendar.
4. Admin: verification review split view.
5. Click-through prototype of the owner walk-in flow, **tested with 3 shop owners during validation** (target: under 30 s).
