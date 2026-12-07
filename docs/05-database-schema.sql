-- =============================================================================
-- VandyGo — PostgreSQL schema (reference DDL)
-- Target: PostgreSQL 16+, extensions: pgcrypto, citext, postgis, btree_gist
--
-- This is the design source of truth. In the codebase it is split into ordered
-- migration files under packages/database/migrations/ and mirrored in Drizzle.
--
-- Conventions
--   * Primary keys: uuid (gen_random_uuid()); app may supply UUIDv7 for locality.
--   * Money: bigint paise (₹1 = 100). Column suffix _paise. Never float/numeric.
--   * Time: timestamptz (UTC). Business-day logic uses Asia/Kolkata in app code.
--   * Periods: tstzrange, always '[)' (inclusive start, exclusive end).
--   * Soft delete: archived_at / deleted_at where history must be preserved.
--   * Every tenant-owned table carries business_id (denormalised) for RLS
--     and for cheap tenant filtering.
-- =============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS citext;
CREATE EXTENSION IF NOT EXISTS postgis;
CREATE EXTENSION IF NOT EXISTS btree_gist;

CREATE SCHEMA IF NOT EXISTS vg;
SET search_path = vg, public;

-- -----------------------------------------------------------------------------
-- Enumerations
-- -----------------------------------------------------------------------------
CREATE TYPE user_status          AS ENUM ('active', 'suspended', 'deleted');
CREATE TYPE session_audience     AS ENUM ('customer', 'owner', 'admin');
CREATE TYPE admin_role           AS ENUM ('super_admin', 'operations', 'support', 'finance');
CREATE TYPE business_status      AS ENUM ('draft', 'submitted', 'under_review', 'changes_requested',
                                          'approved', 'rejected', 'suspended');
CREATE TYPE business_type        AS ENUM ('individual', 'proprietorship', 'partnership', 'llp',
                                          'private_limited', 'other');
CREATE TYPE member_role          AS ENUM ('owner', 'manager', 'front_desk', 'mechanic', 'accountant');
CREATE TYPE member_status        AS ENUM ('invited', 'active', 'removed');
CREATE TYPE doc_review_status    AS ENUM ('pending', 'approved', 'rejected', 'expired');
CREATE TYPE business_doc_type    AS ENUM ('owner_id', 'business_registration', 'gst_certificate',
                                          'rental_permit', 'shop_photo', 'bank_proof', 'other');
CREATE TYPE vehicle_doc_type     AS ENUM ('registration_certificate', 'insurance', 'pollution_certificate',
                                          'permit', 'fitness_certificate', 'other');
CREATE TYPE customer_doc_type    AS ENUM ('driving_licence_front', 'driving_licence_back', 'passport',
                                          'international_driving_permit', 'id_proof_other');
CREATE TYPE kyc_status           AS ENUM ('not_started', 'pending', 'verified', 'rejected');
CREATE TYPE fuel_type            AS ENUM ('petrol', 'diesel', 'electric', 'cng', 'hybrid');
CREATE TYPE transmission_type    AS ENUM ('manual', 'automatic');
CREATE TYPE registration_type    AS ENUM ('commercial_rental', 'private', 'unknown');
-- D2: permit is optional; admin-only (never exposed to customers)
CREATE TYPE permit_status        AS ENUM ('not_provided', 'pending', 'verified', 'rejected', 'expired');
CREATE TYPE vehicle_status       AS ENUM ('draft', 'active', 'inactive', 'archived');
CREATE TYPE moderation_status    AS ENUM ('pending', 'approved', 'rejected');
CREATE TYPE fuel_policy          AS ENUM ('same_to_same', 'full_to_full', 'included');
CREATE TYPE price_rule_kind      AS ENUM ('weekend', 'season', 'specific_dates');
CREATE TYPE occupancy_kind       AS ENUM ('booking', 'maintenance', 'manual_block');
CREATE TYPE booking_channel      AS ENUM ('marketplace', 'walk_in', 'phone', 'whatsapp');
CREATE TYPE booking_mode         AS ENUM ('instant', 'request');
CREATE TYPE booking_status       AS ENUM ('pending_owner', 'awaiting_payment', 'confirmed', 'active',
                                          'completed', 'cancelled', 'rejected', 'expired', 'no_show');
CREATE TYPE actor_type           AS ENUM ('customer', 'business_member', 'admin', 'system');
CREATE TYPE charge_kind          AS ENUM ('rental', 'delivery', 'extra_km', 'late_return', 'fuel', 'damage',
                                          'cleaning', 'addon', 'discount', 'cancellation_fee', 'other');
CREATE TYPE inspection_kind      AS ENUM ('pickup', 'return');
CREATE TYPE payment_purpose      AS ENUM ('advance', 'rental', 'additional_charges', 'deposit');
CREATE TYPE payment_method       AS ENUM ('cash', 'upi_direct', 'card_at_shop', 'bank_transfer', 'gateway');
CREATE TYPE payment_status       AS ENUM ('pending', 'succeeded', 'failed', 'cancelled');
CREATE TYPE deposit_status       AS ENUM ('not_collected', 'held', 'partially_refunded', 'refunded', 'forfeited');
CREATE TYPE refund_status        AS ENUM ('pending', 'processed', 'failed');
CREATE TYPE commission_model     AS ENUM ('free', 'commission', 'subscription', 'hybrid');
CREATE TYPE ledger_status        AS ENUM ('accrued', 'invoiced', 'paid', 'waived', 'reversed');
CREATE TYPE invoice_status       AS ENUM ('draft', 'issued', 'paid', 'overdue', 'void');
CREATE TYPE review_status        AS ENUM ('published', 'hidden', 'removed');
CREATE TYPE report_target        AS ENUM ('review', 'business', 'vehicle', 'customer');
CREATE TYPE report_status        AS ENUM ('open', 'actioned', 'dismissed');
CREATE TYPE dispute_status       AS ENUM ('open', 'awaiting_customer', 'awaiting_business', 'resolved', 'closed');
CREATE TYPE notification_channel AS ENUM ('in_app', 'sms', 'email', 'whatsapp');
CREATE TYPE delivery_status      AS ENUM ('queued', 'sent', 'delivered', 'failed');

-- -----------------------------------------------------------------------------
-- Shared trigger: updated_at
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION vg.touch_updated_at() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN NEW.updated_at := now(); RETURN NEW; END $$;

-- =============================================================================
-- IDENTITY
-- =============================================================================
CREATE TABLE users (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  phone_e164      text UNIQUE,                         -- +91XXXXXXXXXX
  phone_verified_at timestamptz,
  email           citext UNIQUE,
  email_verified_at timestamptz,
  password_hash   text,                                -- argon2id; null for OTP-only users
  display_name    text,
  status          user_status NOT NULL DEFAULT 'active',
  locale          text NOT NULL DEFAULT 'en-IN',
  created_at      timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now(),
  deleted_at      timestamptz,
  CONSTRAINT users_contact_present CHECK (phone_e164 IS NOT NULL OR email IS NOT NULL),
  CONSTRAINT users_phone_format CHECK (phone_e164 IS NULL OR phone_e164 ~ '^\+[1-9][0-9]{7,14}$')
);
CREATE TRIGGER users_touch BEFORE UPDATE ON users FOR EACH ROW EXECUTE FUNCTION touch_updated_at();

-- Sessions are audience-scoped: a customer session can never call owner/admin routes.
CREATE TABLE auth_sessions (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id         uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  audience        session_audience NOT NULL,
  token_hash      bytea NOT NULL UNIQUE,               -- sha256 of opaque cookie token
  ip_address      inet,
  user_agent      text,
  mfa_verified_at timestamptz,
  expires_at      timestamptz NOT NULL,
  revoked_at      timestamptz,
  created_at      timestamptz NOT NULL DEFAULT now(),
  last_seen_at    timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX auth_sessions_user_idx ON auth_sessions (user_id) WHERE revoked_at IS NULL;

CREATE TABLE auth_otp_challenges (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  phone_e164      text NOT NULL,
  purpose         text NOT NULL,                       -- login | phone_change | sensitive_action
  code_hash       bytea NOT NULL,
  attempts        smallint NOT NULL DEFAULT 0,
  expires_at      timestamptz NOT NULL,
  consumed_at     timestamptz,
  ip_address      inet,
  created_at      timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX auth_otp_phone_recent_idx ON auth_otp_challenges (phone_e164, created_at DESC);

CREATE TABLE auth_totp_factors (
  user_id         uuid PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  secret_encrypted bytea NOT NULL,                     -- envelope-encrypted with app key
  confirmed_at    timestamptz,
  recovery_codes_hash bytea[] NOT NULL DEFAULT '{}'
);

CREATE TABLE platform_admins (
  user_id         uuid PRIMARY KEY REFERENCES users(id),
  role            admin_role NOT NULL,
  is_active       boolean NOT NULL DEFAULT true,
  created_by      uuid REFERENCES users(id),
  created_at      timestamptz NOT NULL DEFAULT now()
);

-- =============================================================================
-- CATALOG (platform-managed reference data)
-- =============================================================================
CREATE TABLE cities (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  slug            text NOT NULL UNIQUE,                -- 'pondicherry'
  name            text NOT NULL,
  state           text NOT NULL,                       -- 'Puducherry'
  timezone        text NOT NULL DEFAULT 'Asia/Kolkata',
  center          geography(Point, 4326) NOT NULL,
  default_radius_m integer NOT NULL DEFAULT 15000,
  is_live         boolean NOT NULL DEFAULT false,
  created_at      timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE localities (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  city_id         uuid NOT NULL REFERENCES cities(id),
  slug            text NOT NULL,                       -- 'white-town', 'auroville', 'villianur'
  name            text NOT NULL,
  center          geography(Point, 4326) NOT NULL,
  boundary        geography(MultiPolygon, 4326),
  is_active       boolean NOT NULL DEFAULT true,
  UNIQUE (city_id, slug)
);
CREATE INDEX localities_center_gix ON localities USING gist (center);

CREATE TABLE vehicle_categories (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  slug            text NOT NULL UNIQUE,                -- scooter | bike | car | ev_scooter | cycle
  name            text NOT NULL,
  min_driver_age  smallint NOT NULL DEFAULT 18,
  required_licence_classes text[] NOT NULL DEFAULT '{}', -- e.g. {'MCWOG'} / {'MCWG'} / {'LMV'}
  sort_order      smallint NOT NULL DEFAULT 0,
  is_active       boolean NOT NULL DEFAULT true
);

CREATE TABLE vehicle_brands (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  slug            text NOT NULL UNIQUE,
  name            text NOT NULL,
  is_active       boolean NOT NULL DEFAULT true
);

CREATE TABLE vehicle_models (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  brand_id        uuid NOT NULL REFERENCES vehicle_brands(id),
  category_id     uuid NOT NULL REFERENCES vehicle_categories(id),
  slug            text NOT NULL,
  name            text NOT NULL,                       -- 'Activa 6G'
  fuel            fuel_type NOT NULL,
  transmission    transmission_type NOT NULL,
  seats           smallint NOT NULL CHECK (seats BETWEEN 1 AND 15),
  engine_cc       smallint,
  default_image_key text,
  is_active       boolean NOT NULL DEFAULT true,
  UNIQUE (brand_id, slug)
);
CREATE INDEX vehicle_models_category_idx ON vehicle_models (category_id);

-- =============================================================================
-- BUSINESS (tenant root)
-- =============================================================================
CREATE TABLE businesses (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  slug            text NOT NULL UNIQUE,                -- public URL: /shops/{slug}
  display_name    text NOT NULL,
  legal_name      text,
  business_type   business_type NOT NULL,
  gstin           text,
  pan_last4       text,                                -- never full PAN in plain columns
  contact_phone   text NOT NULL,
  contact_email   citext,
  whatsapp_phone  text,
  description     text,
  logo_key        text,
  status          business_status NOT NULL DEFAULT 'draft',
  status_reason   text,
  submitted_at    timestamptz,
  approved_at     timestamptz,
  suspended_at    timestamptz,
  instant_booking_default boolean NOT NULL DEFAULT false,
  owner_response_sla_minutes smallint NOT NULL DEFAULT 60
                  CHECK (owner_response_sla_minutes BETWEEN 15 AND 120),
  serves_foreign_nationals boolean NOT NULL DEFAULT true,
  -- D2: rental permit optional; ADMIN-ONLY, excluded from public views/DTOs. Set by admin review of a
  -- 'rental_permit' business_document; nightly job flips verified -> expired.
  rental_permit_status permit_status NOT NULL DEFAULT 'not_provided',
  rental_permit_valid_until date,
  rental_permit_verified_at timestamptz,
  CONSTRAINT businesses_permit_dates CHECK (
    rental_permit_status <> 'verified' OR rental_permit_valid_until IS NOT NULL),
  -- denormalised aggregates (worker-maintained)
  rating_avg      numeric(3,2),
  rating_count    integer NOT NULL DEFAULT 0,
  response_rate_30d numeric(4,3),                      -- 0..1
  median_response_minutes_30d integer,
  owner_cancellation_rate_90d numeric(4,3),
  created_by      uuid NOT NULL REFERENCES users(id),
  created_at      timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT businesses_gstin_format CHECK (gstin IS NULL OR gstin ~ '^[0-9]{2}[A-Z0-9]{13}$')
);
CREATE INDEX businesses_status_idx ON businesses (status);
CREATE TRIGGER businesses_touch BEFORE UPDATE ON businesses FOR EACH ROW EXECUTE FUNCTION touch_updated_at();

CREATE TABLE business_members (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id     uuid NOT NULL REFERENCES businesses(id),
  user_id         uuid REFERENCES users(id),           -- null while invitation pending
  invited_phone   text,
  role            member_role NOT NULL,
  branch_ids      uuid[],                              -- null = all branches
  status          member_status NOT NULL DEFAULT 'invited',
  invited_by      uuid REFERENCES users(id),
  invite_token_hash bytea,
  invite_expires_at timestamptz,
  created_at      timestamptz NOT NULL DEFAULT now(),
  removed_at      timestamptz
);
CREATE UNIQUE INDEX business_members_active_uq ON business_members (business_id, user_id)
  WHERE status <> 'removed' AND user_id IS NOT NULL;
CREATE INDEX business_members_user_idx ON business_members (user_id) WHERE status = 'active';
-- exactly one active 'owner' per business
CREATE UNIQUE INDEX business_one_owner_uq ON business_members (business_id)
  WHERE role = 'owner' AND status = 'active';

CREATE TABLE business_documents (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id     uuid NOT NULL REFERENCES businesses(id),
  doc_type        business_doc_type NOT NULL,
  storage_key     text NOT NULL,                       -- private bucket
  file_sha256     bytea NOT NULL,
  mime_type       text NOT NULL,
  document_number_masked text,
  valid_until     date,
  review_status   doc_review_status NOT NULL DEFAULT 'pending',
  review_note     text,
  reviewed_by     uuid REFERENCES users(id),
  reviewed_at     timestamptz,
  uploaded_by     uuid NOT NULL REFERENCES users(id),
  created_at      timestamptz NOT NULL DEFAULT now(),
  superseded_at   timestamptz
);
CREATE INDEX business_documents_business_idx ON business_documents (business_id) WHERE superseded_at IS NULL;

CREATE TABLE business_verification_reviews (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id     uuid NOT NULL REFERENCES businesses(id),
  decision        business_status NOT NULL
                  CHECK (decision IN ('approved', 'rejected', 'changes_requested', 'suspended')),
  checklist       jsonb NOT NULL,                      -- [{item, passed, note}]
  reason          text,
  reviewer_id     uuid NOT NULL REFERENCES users(id),
  created_at      timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE branches (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id     uuid NOT NULL REFERENCES businesses(id),
  city_id         uuid NOT NULL REFERENCES cities(id),
  locality_id     uuid REFERENCES localities(id),
  name            text NOT NULL,
  address_line    text NOT NULL,
  postal_code     text NOT NULL,
  location        geography(Point, 4326) NOT NULL,
  contact_phone   text NOT NULL,
  turnaround_minutes smallint NOT NULL DEFAULT 60 CHECK (turnaround_minutes BETWEEN 0 AND 720),
  delivery_enabled boolean NOT NULL DEFAULT false,
  delivery_radius_m integer,
  delivery_fee_paise bigint CHECK (delivery_fee_paise >= 0),
  pickup_instructions text,
  is_active       boolean NOT NULL DEFAULT true,
  created_at      timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now(),
  archived_at     timestamptz
);
CREATE INDEX branches_business_idx ON branches (business_id);
CREATE INDEX branches_location_gix ON branches USING gist (location);
CREATE INDEX branches_city_idx ON branches (city_id) WHERE is_active AND archived_at IS NULL;

CREATE TABLE branch_hours (
  branch_id       uuid NOT NULL REFERENCES branches(id) ON DELETE CASCADE,
  business_id     uuid NOT NULL REFERENCES businesses(id),
  weekday         smallint NOT NULL CHECK (weekday BETWEEN 0 AND 6),  -- 0 = Sunday (IST)
  opens_at        time NOT NULL,
  closes_at       time NOT NULL,
  PRIMARY KEY (branch_id, weekday, opens_at),
  CHECK (closes_at > opens_at)
);

CREATE TABLE branch_closures (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  branch_id       uuid NOT NULL REFERENCES branches(id) ON DELETE CASCADE,
  business_id     uuid NOT NULL REFERENCES businesses(id),
  closed_on       date NOT NULL,
  reason          text,
  UNIQUE (branch_id, closed_on)
);

CREATE TABLE rental_policies (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id     uuid NOT NULL REFERENCES businesses(id),
  name            text NOT NULL,
  -- cancellation tiers: [{hours_before_pickup: 24, refund_pct: 100}, {.., 0, 50}]
  cancellation_tiers jsonb NOT NULL,
  min_driver_age  smallint,
  documents_required customer_doc_type[] NOT NULL DEFAULT '{driving_licence_front,driving_licence_back}',
  terms_markdown  text NOT NULL,
  version         integer NOT NULL DEFAULT 1,
  is_default      boolean NOT NULL DEFAULT false,
  created_at      timestamptz NOT NULL DEFAULT now(),
  archived_at     timestamptz
);
CREATE UNIQUE INDEX rental_policies_default_uq ON rental_policies (business_id) WHERE is_default AND archived_at IS NULL;

-- =============================================================================
-- FLEET
-- =============================================================================
CREATE TABLE rate_plans (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id     uuid NOT NULL REFERENCES businesses(id),
  name            text NOT NULL,                       -- 'Scooter standard'
  hourly_price_paise bigint CHECK (hourly_price_paise > 0),
  min_hours       smallint CHECK (min_hours BETWEEN 1 AND 24),
  daily_price_paise bigint NOT NULL CHECK (daily_price_paise > 0),
  weekly_price_paise bigint CHECK (weekly_price_paise > 0),
  monthly_price_paise bigint CHECK (monthly_price_paise > 0),
  deposit_paise   bigint NOT NULL DEFAULT 0 CHECK (deposit_paise >= 0),
  included_km_per_day integer CHECK (included_km_per_day > 0),  -- null = unlimited
  extra_km_paise  bigint CHECK (extra_km_paise >= 0),
  late_fee_per_hour_paise bigint NOT NULL DEFAULT 0 CHECK (late_fee_per_hour_paise >= 0),
  late_grace_minutes smallint NOT NULL DEFAULT 60,
  fuel_policy     fuel_policy NOT NULL DEFAULT 'same_to_same',
  included_items  text,                                -- 'One helmet'
  rental_policy_id uuid REFERENCES rental_policies(id),
  is_active       boolean NOT NULL DEFAULT true,
  created_at      timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now(),
  CHECK ((hourly_price_paise IS NULL) = (min_hours IS NULL)),
  CHECK ((included_km_per_day IS NULL) OR (extra_km_paise IS NOT NULL))
);
CREATE INDEX rate_plans_business_idx ON rate_plans (business_id);

-- Weekend/seasonal adjustments. Highest priority wins for a given rental day.
CREATE TABLE rate_plan_rules (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  rate_plan_id    uuid NOT NULL REFERENCES rate_plans(id) ON DELETE CASCADE,
  business_id     uuid NOT NULL REFERENCES businesses(id),
  kind            price_rule_kind NOT NULL,
  weekdays        smallint[],                          -- for 'weekend': {0,6}
  date_range      daterange,                           -- for 'season' / 'specific_dates'
  daily_price_paise bigint NOT NULL CHECK (daily_price_paise > 0),
  priority        smallint NOT NULL DEFAULT 0,
  label           text,                                -- 'New Year peak'
  CHECK ((kind = 'weekend' AND weekdays IS NOT NULL) OR (kind <> 'weekend' AND date_range IS NOT NULL))
);
CREATE INDEX rate_plan_rules_plan_idx ON rate_plan_rules (rate_plan_id);

-- A vehicle row = one physical unit.
CREATE TABLE vehicles (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id     uuid NOT NULL REFERENCES businesses(id),
  branch_id       uuid NOT NULL REFERENCES branches(id),
  model_id        uuid NOT NULL REFERENCES vehicle_models(id),
  rate_plan_id    uuid NOT NULL REFERENCES rate_plans(id),
  registration_number text NOT NULL,                   -- normalised: upper, no spaces
  registration_type registration_type NOT NULL DEFAULT 'unknown',
  manufacture_year smallint CHECK (manufacture_year BETWEEN 1990 AND 2100),
  colour          text,
  odometer_km     integer CHECK (odometer_km >= 0),
  status          vehicle_status NOT NULL DEFAULT 'draft',
  is_listed       boolean NOT NULL DEFAULT true,       -- false = walk-in only
  instant_booking boolean,                             -- null = business default
  moderation_status moderation_status NOT NULL DEFAULT 'pending',
  moderation_note text,
  insurance_valid_until date,
  registration_valid_until date,
  puc_valid_until date,
  permit_valid_until date,
  notes_internal  text,
  created_at      timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now(),
  archived_at     timestamptz,
  CONSTRAINT vehicles_regno_format CHECK (registration_number ~ '^[A-Z0-9]{6,12}$')
);
-- registration number unique platform-wide among non-archived vehicles (fraud control)
CREATE UNIQUE INDEX vehicles_regno_active_uq ON vehicles (registration_number) WHERE archived_at IS NULL;
CREATE INDEX vehicles_business_idx ON vehicles (business_id);
CREATE INDEX vehicles_search_idx ON vehicles (branch_id, model_id, rate_plan_id)
  WHERE status = 'active' AND is_listed AND moderation_status = 'approved' AND archived_at IS NULL;
CREATE TRIGGER vehicles_touch BEFORE UPDATE ON vehicles FOR EACH ROW EXECUTE FUNCTION touch_updated_at();

CREATE TABLE vehicle_images (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id     uuid NOT NULL REFERENCES businesses(id),
  vehicle_id      uuid REFERENCES vehicles(id) ON DELETE CASCADE,
  -- Offer-level gallery: images may be shared across identical units by model
  model_id        uuid REFERENCES vehicle_models(id),
  branch_id       uuid REFERENCES branches(id),
  storage_key     text NOT NULL,                       -- public bucket
  width           integer, height integer,
  sort_order      smallint NOT NULL DEFAULT 0,
  moderation_status moderation_status NOT NULL DEFAULT 'pending',
  created_at      timestamptz NOT NULL DEFAULT now(),
  CHECK (vehicle_id IS NOT NULL OR (model_id IS NOT NULL AND branch_id IS NOT NULL))
);
CREATE INDEX vehicle_images_vehicle_idx ON vehicle_images (vehicle_id, sort_order);
CREATE INDEX vehicle_images_offer_idx ON vehicle_images (branch_id, model_id, sort_order);

CREATE TABLE vehicle_documents (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id     uuid NOT NULL REFERENCES businesses(id),
  vehicle_id      uuid NOT NULL REFERENCES vehicles(id),
  doc_type        vehicle_doc_type NOT NULL,
  storage_key     text NOT NULL,                       -- private bucket
  file_sha256     bytea NOT NULL,
  valid_from      date,
  valid_until     date,
  review_status   doc_review_status NOT NULL DEFAULT 'pending',
  uploaded_by     uuid NOT NULL REFERENCES users(id),
  created_at      timestamptz NOT NULL DEFAULT now(),
  superseded_at   timestamptz
);
CREATE INDEX vehicle_documents_expiry_idx ON vehicle_documents (valid_until) WHERE superseded_at IS NULL;

CREATE TABLE maintenance_records (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id     uuid NOT NULL REFERENCES businesses(id),
  vehicle_id      uuid NOT NULL REFERENCES vehicles(id),
  title           text NOT NULL,                       -- 'General service'
  scheduled_for   tstzrange NOT NULL,
  completed_at    timestamptz,
  odometer_km     integer,
  cost_paise      bigint CHECK (cost_paise >= 0),
  vendor          text,
  notes           text,
  created_by      uuid NOT NULL REFERENCES users(id),
  created_at      timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX maintenance_vehicle_idx ON maintenance_records (vehicle_id);

-- =============================================================================
-- CUSTOMERS
-- =============================================================================
CREATE TABLE customer_profiles (
  user_id         uuid PRIMARY KEY REFERENCES users(id),
  full_name       text NOT NULL,
  date_of_birth   date,
  nationality     text NOT NULL DEFAULT 'IN',          -- ISO 3166-1 alpha-2
  emergency_contact_name text,
  emergency_contact_phone text,
  licence_number_masked text,                          -- 'TN01 ********1234'
  licence_classes text[] NOT NULL DEFAULT '{}',
  licence_valid_until date,
  kyc_status      kyc_status NOT NULL DEFAULT 'not_started',
  kyc_verified_at timestamptz,
  marketing_opt_in boolean NOT NULL DEFAULT false,
  created_at      timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE customer_documents (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id         uuid NOT NULL REFERENCES users(id),
  doc_type        customer_doc_type NOT NULL,
  storage_key     text NOT NULL,                       -- private bucket, SSE-KMS
  file_sha256     bytea NOT NULL,
  mime_type       text NOT NULL,
  review_status   doc_review_status NOT NULL DEFAULT 'pending',
  review_note     text,
  reviewed_by     uuid REFERENCES users(id),
  reviewed_at     timestamptz,
  created_at      timestamptz NOT NULL DEFAULT now(),
  superseded_at   timestamptz,
  purge_after     date                                 -- set by retention job
);
CREATE INDEX customer_documents_user_idx ON customer_documents (user_id) WHERE superseded_at IS NULL;

-- Business-side view of a customer (supports walk-ins without a platform account).
CREATE TABLE business_customers (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id     uuid NOT NULL REFERENCES businesses(id),
  user_id         uuid REFERENCES users(id),           -- null for walk-ins
  name            text NOT NULL,
  phone_e164      text NOT NULL,
  notes           text,                                -- private to the business
  is_blocked      boolean NOT NULL DEFAULT false,
  block_reason    text,
  first_booking_at timestamptz,
  bookings_count  integer NOT NULL DEFAULT 0,
  created_at      timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX business_customers_user_uq ON business_customers (business_id, user_id) WHERE user_id IS NOT NULL;
CREATE INDEX business_customers_phone_idx ON business_customers (business_id, phone_e164);

-- =============================================================================
-- BOOKINGS
-- =============================================================================
CREATE SEQUENCE booking_code_seq;

CREATE TABLE bookings (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  code            text NOT NULL UNIQUE,                -- 'VG-7K3M9Q' (human reference)
  business_id     uuid NOT NULL REFERENCES businesses(id),
  branch_id       uuid NOT NULL REFERENCES branches(id),
  vehicle_id      uuid NOT NULL REFERENCES vehicles(id),   -- allocated unit (reassignable)
  model_id        uuid NOT NULL REFERENCES vehicle_models(id),
  rate_plan_id    uuid NOT NULL REFERENCES rate_plans(id),
  customer_user_id uuid REFERENCES users(id),          -- null for walk-ins
  business_customer_id uuid NOT NULL REFERENCES business_customers(id),
  channel         booking_channel NOT NULL,
  mode            booking_mode NOT NULL,
  status          booking_status NOT NULL,
  rental_period   tstzrange NOT NULL,                  -- [pickup, return) as booked
  actual_pickup_at timestamptz,
  actual_return_at timestamptz,
  respond_by      timestamptz,                         -- owner SLA (request mode)
  payment_due_by  timestamptz,                         -- awaiting_payment hold (P2)
  delivery_requested boolean NOT NULL DEFAULT false,
  delivery_address text,
  delivery_location geography(Point, 4326),
  -- Snapshots (immutable after creation): price lines, policy, rate plan.
  pricing_snapshot jsonb NOT NULL,
  policy_snapshot  jsonb NOT NULL,
  currency        char(3) NOT NULL DEFAULT 'INR',
  rental_total_paise bigint NOT NULL CHECK (rental_total_paise >= 0),
  deposit_paise   bigint NOT NULL CHECK (deposit_paise >= 0),
  grand_total_paise bigint NOT NULL CHECK (grand_total_paise >= 0),  -- excl. deposit
  quote_id        uuid,
  customer_note   text,
  cancellation_reason text,
  cancelled_by    actor_type,
  cancelled_at    timestamptz,
  completed_at    timestamptz,
  created_by_user_id uuid REFERENCES users(id),
  created_at      timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now(),
  version         integer NOT NULL DEFAULT 1,          -- optimistic concurrency for edits
  CONSTRAINT bookings_period_valid CHECK (lower(rental_period) < upper(rental_period)
                                          AND NOT lower_inf(rental_period) AND NOT upper_inf(rental_period)),
  CONSTRAINT bookings_marketplace_has_customer CHECK (channel <> 'marketplace' OR customer_user_id IS NOT NULL),
  CONSTRAINT bookings_request_has_deadline CHECK (status <> 'pending_owner' OR respond_by IS NOT NULL)
);
CREATE INDEX bookings_business_status_idx ON bookings (business_id, status, lower(rental_period));
CREATE INDEX bookings_customer_idx ON bookings (customer_user_id, created_at DESC);
CREATE INDEX bookings_vehicle_idx ON bookings (vehicle_id, lower(rental_period));
CREATE INDEX bookings_pending_deadline_idx ON bookings (respond_by) WHERE status = 'pending_owner';
CREATE INDEX bookings_active_due_idx ON bookings (upper(rental_period)) WHERE status = 'active';
CREATE TRIGGER bookings_touch BEFORE UPDATE ON bookings FOR EACH ROW EXECUTE FUNCTION touch_updated_at();

-- -----------------------------------------------------------------------------
-- AVAILABILITY: the single source of truth for whether a vehicle is free.
-- Every booking hold, confirmed booking, maintenance window and manual block
-- is a row here. The exclusion constraint makes overlapping *unreleased* rows
-- for the same vehicle impossible, regardless of concurrency.
-- -----------------------------------------------------------------------------
CREATE TABLE vehicle_occupancies (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id     uuid NOT NULL REFERENCES businesses(id),
  vehicle_id      uuid NOT NULL REFERENCES vehicles(id),
  kind            occupancy_kind NOT NULL,
  booking_id      uuid REFERENCES bookings(id),
  maintenance_id  uuid REFERENCES maintenance_records(id),
  period          tstzrange NOT NULL,                  -- includes turnaround buffer for bookings
  hold_expires_at timestamptz,                         -- non-null = tentative hold
  released_at     timestamptz,                         -- non-null = no longer blocks inventory
  release_reason  text,
  note            text,
  created_by      uuid REFERENCES users(id),
  created_at      timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT occ_period_valid CHECK (
    NOT isempty(period) AND NOT lower_inf(period) AND NOT upper_inf(period)
    AND lower_inc(period) AND NOT upper_inc(period)),
  CONSTRAINT occ_kind_link CHECK (
    (kind = 'booking'     AND booking_id IS NOT NULL AND maintenance_id IS NULL) OR
    (kind = 'maintenance' AND booking_id IS NULL) OR
    (kind = 'manual_block' AND booking_id IS NULL AND maintenance_id IS NULL)),
  CONSTRAINT occ_hold_only_for_bookings CHECK (hold_expires_at IS NULL OR kind = 'booking'),
  -- THE double-booking guard:
  CONSTRAINT occ_no_overlap EXCLUDE USING gist (
    vehicle_id WITH =,
    period     WITH &&
  ) WHERE (released_at IS NULL)
);
-- at most one live occupancy per booking
CREATE UNIQUE INDEX occ_one_live_per_booking ON vehicle_occupancies (booking_id)
  WHERE released_at IS NULL AND booking_id IS NOT NULL;
CREATE INDEX occ_expiring_holds_idx ON vehicle_occupancies (hold_expires_at)
  WHERE released_at IS NULL AND hold_expires_at IS NOT NULL;
CREATE INDEX occ_business_idx ON vehicle_occupancies (business_id, lower(period));
-- (the exclusion constraint's GiST index on (vehicle_id, period) also serves search NOT EXISTS lookups)

-- Releases expired tentative holds for given vehicles and expires their bookings.
-- Called lazily inside booking transactions and periodically by the worker.
CREATE OR REPLACE FUNCTION vg.release_expired_holds(p_vehicle_ids uuid[] DEFAULT NULL)
RETURNS integer LANGUAGE plpgsql AS $$
DECLARE n integer;
BEGIN
  WITH expired AS (
    UPDATE vehicle_occupancies o
       SET released_at = now(), release_reason = 'hold_expired'
     WHERE o.released_at IS NULL
       AND o.hold_expires_at IS NOT NULL
       AND o.hold_expires_at <= now()
       AND (p_vehicle_ids IS NULL OR o.vehicle_id = ANY (p_vehicle_ids))
    RETURNING o.booking_id
  ), upd AS (
    UPDATE bookings b
       SET status = 'expired', version = b.version + 1
      FROM expired e
     WHERE b.id = e.booking_id
       AND b.status IN ('pending_owner', 'awaiting_payment')
    RETURNING b.id, b.status
  )
  INSERT INTO booking_status_history (booking_id, business_id, from_status, to_status, actor_type, reason)
  SELECT u.id, b.business_id, NULL, 'expired', 'system', 'hold_expired'
    FROM upd u JOIN bookings b ON b.id = u.id;
  GET DIAGNOSTICS n = ROW_COUNT;
  RETURN n;
END $$;

CREATE TABLE booking_status_history (
  id              bigserial PRIMARY KEY,
  booking_id      uuid NOT NULL REFERENCES bookings(id),
  business_id     uuid NOT NULL REFERENCES businesses(id),
  from_status     booking_status,
  to_status       booking_status NOT NULL,
  actor_type      actor_type NOT NULL,
  actor_user_id   uuid REFERENCES users(id),
  reason          text,
  metadata        jsonb,
  created_at      timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX booking_status_history_booking_idx ON booking_status_history (booking_id, created_at);

CREATE TABLE booking_charges (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id      uuid NOT NULL REFERENCES bookings(id),
  business_id     uuid NOT NULL REFERENCES businesses(id),
  kind            charge_kind NOT NULL,
  description     text NOT NULL,                       -- '2 days × ₹400 (weekday)'
  quantity        numeric(10,2) NOT NULL DEFAULT 1,
  unit_amount_paise bigint NOT NULL,
  amount_paise    bigint NOT NULL,                     -- negative for discounts
  is_post_rental  boolean NOT NULL DEFAULT false,      -- added at return
  evidence_keys   text[] NOT NULL DEFAULT '{}',        -- damage photos
  created_by      uuid REFERENCES users(id),
  created_at      timestamptz NOT NULL DEFAULT now(),
  voided_at       timestamptz
);
CREATE INDEX booking_charges_booking_idx ON booking_charges (booking_id);

CREATE TABLE booking_extensions (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id      uuid NOT NULL REFERENCES bookings(id),
  business_id     uuid NOT NULL REFERENCES businesses(id),
  requested_by    actor_type NOT NULL,
  old_period      tstzrange NOT NULL,
  new_period      tstzrange NOT NULL,
  price_delta_paise bigint NOT NULL,
  status          text NOT NULL CHECK (status IN ('requested', 'approved', 'rejected', 'conflict')),
  decided_by      uuid REFERENCES users(id),
  created_at      timestamptz NOT NULL DEFAULT now(),
  decided_at      timestamptz
);

CREATE TABLE rental_agreements (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id      uuid NOT NULL UNIQUE REFERENCES bookings(id),
  business_id     uuid NOT NULL REFERENCES businesses(id),
  template_version text NOT NULL,
  storage_key     text NOT NULL,                       -- private bucket PDF
  content_sha256  bytea NOT NULL,
  accepted_by_customer_at timestamptz,
  accepted_ip     inet,
  signature_key   text,                                -- captured signature image (P2)
  created_at      timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE vehicle_inspections (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id      uuid NOT NULL REFERENCES bookings(id),
  business_id     uuid NOT NULL REFERENCES businesses(id),
  vehicle_id      uuid NOT NULL REFERENCES vehicles(id),
  kind            inspection_kind NOT NULL,
  odometer_km     integer NOT NULL CHECK (odometer_km >= 0),
  fuel_level_pct  smallint NOT NULL CHECK (fuel_level_pct BETWEEN 0 AND 100),
  battery_level_pct smallint CHECK (battery_level_pct BETWEEN 0 AND 100),
  condition_notes text,
  identity_verified boolean,                           -- pickup only
  checklist       jsonb NOT NULL DEFAULT '{}',         -- {helmet: true, mirrors: true}
  photo_keys      text[] NOT NULL DEFAULT '{}',
  recorded_by     uuid NOT NULL REFERENCES users(id),
  recorded_at     timestamptz NOT NULL DEFAULT now(),
  UNIQUE (booking_id, kind)
);

-- =============================================================================
-- MONEY
-- =============================================================================
CREATE TABLE payments (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id      uuid NOT NULL REFERENCES bookings(id),
  business_id     uuid NOT NULL REFERENCES businesses(id),
  purpose         payment_purpose NOT NULL,
  method          payment_method NOT NULL,
  status          payment_status NOT NULL,
  amount_paise    bigint NOT NULL CHECK (amount_paise > 0),
  received_by     text NOT NULL CHECK (received_by IN ('business', 'platform_gateway')),
  gateway         text,                                -- 'razorpay' | 'cashfree'
  gateway_order_id text,
  gateway_payment_id text,
  gateway_fee_paise bigint,
  reference       text,                                -- UPI ref / receipt no.
  recorded_by     uuid REFERENCES users(id),
  paid_at         timestamptz,
  created_at      timestamptz NOT NULL DEFAULT now(),
  idempotency_key text
);
CREATE UNIQUE INDEX payments_gateway_payment_uq ON payments (gateway, gateway_payment_id) WHERE gateway_payment_id IS NOT NULL;
CREATE UNIQUE INDEX payments_idem_uq ON payments (business_id, idempotency_key) WHERE idempotency_key IS NOT NULL;
CREATE INDEX payments_booking_idx ON payments (booking_id);

CREATE TABLE deposits (
  booking_id      uuid PRIMARY KEY REFERENCES bookings(id),
  business_id     uuid NOT NULL REFERENCES businesses(id),
  required_paise  bigint NOT NULL CHECK (required_paise >= 0),
  collected_paise bigint NOT NULL DEFAULT 0 CHECK (collected_paise >= 0),
  deducted_paise  bigint NOT NULL DEFAULT 0 CHECK (deducted_paise >= 0),
  refunded_paise  bigint NOT NULL DEFAULT 0 CHECK (refunded_paise >= 0),
  status          deposit_status NOT NULL DEFAULT 'not_collected',
  held_by         text NOT NULL DEFAULT 'business' CHECK (held_by IN ('business', 'gateway_escrow')),
  updated_at      timestamptz NOT NULL DEFAULT now(),
  CHECK (deducted_paise + refunded_paise <= collected_paise)
);

CREATE TABLE refunds (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id      uuid NOT NULL REFERENCES bookings(id),
  business_id     uuid NOT NULL REFERENCES businesses(id),
  payment_id      uuid REFERENCES payments(id),        -- null for deposit refunds paid by owner in cash/UPI
  reason          text NOT NULL CHECK (reason IN ('deposit_return', 'cancellation', 'overcharge', 'dispute', 'late_payment_after_expiry')),
  method          payment_method NOT NULL,
  amount_paise    bigint NOT NULL CHECK (amount_paise > 0),
  status          refund_status NOT NULL DEFAULT 'pending',
  gateway_refund_id text UNIQUE,
  reference       text,
  recorded_by     uuid REFERENCES users(id),
  processed_at    timestamptz,
  created_at      timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX refunds_booking_idx ON refunds (booking_id);

-- Webhook inbox: store first, process idempotently.
CREATE TABLE gateway_events (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  gateway         text NOT NULL,
  event_id        text NOT NULL,
  event_type      text NOT NULL,
  payload         jsonb NOT NULL,
  signature_valid boolean NOT NULL,
  received_at     timestamptz NOT NULL DEFAULT now(),
  processed_at    timestamptz,
  processing_error text,
  UNIQUE (gateway, event_id)
);

CREATE TABLE commission_plans (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name            text NOT NULL,                       -- 'Founding partner 0%', 'Standard 8%'
  model           commission_model NOT NULL,
  commission_bps  integer NOT NULL DEFAULT 0 CHECK (commission_bps BETWEEN 0 AND 5000),  -- 800 = 8%
  min_commission_paise bigint NOT NULL DEFAULT 0,
  max_commission_paise bigint,                         -- cap per booking
  subscription_monthly_paise bigint NOT NULL DEFAULT 0,
  applies_to_channels booking_channel[] NOT NULL DEFAULT '{marketplace}',
  is_active       boolean NOT NULL DEFAULT true,
  created_at      timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE business_commission_assignments (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id     uuid NOT NULL REFERENCES businesses(id),
  commission_plan_id uuid NOT NULL REFERENCES commission_plans(id),
  effective       daterange NOT NULL,
  assigned_by     uuid NOT NULL REFERENCES users(id),
  created_at      timestamptz NOT NULL DEFAULT now(),
  EXCLUDE USING gist (business_id WITH =, effective WITH &&)
);

CREATE TABLE platform_commissions (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id      uuid NOT NULL UNIQUE REFERENCES bookings(id),
  business_id     uuid NOT NULL REFERENCES businesses(id),
  commission_plan_id uuid NOT NULL REFERENCES commission_plans(id),
  base_amount_paise bigint NOT NULL,                   -- commissionable amount (rental + delivery, excl. deposit & damage)
  rate_bps        integer NOT NULL,
  commission_paise bigint NOT NULL,
  tax_paise       bigint NOT NULL DEFAULT 0,           -- GST on commission, if applicable
  gateway_fee_paise bigint NOT NULL DEFAULT 0,
  status          ledger_status NOT NULL DEFAULT 'accrued',
  invoice_id      uuid,
  accrued_at      timestamptz NOT NULL DEFAULT now(),
  reversed_at     timestamptz,
  reversal_reason text
);
CREATE INDEX platform_commissions_business_idx ON platform_commissions (business_id, status);

CREATE TABLE platform_invoices (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id     uuid NOT NULL REFERENCES businesses(id),
  invoice_number  text NOT NULL UNIQUE,                -- 'VG/2027-28/000123'
  period          daterange NOT NULL,
  subtotal_paise  bigint NOT NULL,
  tax_paise       bigint NOT NULL,
  total_paise     bigint NOT NULL,
  status          invoice_status NOT NULL DEFAULT 'draft',
  due_on          date,
  pdf_key         text,
  issued_at       timestamptz,
  paid_at         timestamptz,
  created_at      timestamptz NOT NULL DEFAULT now(),
  UNIQUE (business_id, period)
);
ALTER TABLE platform_commissions
  ADD CONSTRAINT platform_commissions_invoice_fk FOREIGN KEY (invoice_id) REFERENCES platform_invoices(id);

-- =============================================================================
-- TRUST & SAFETY
-- =============================================================================
CREATE TABLE reviews (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id      uuid NOT NULL UNIQUE REFERENCES bookings(id),   -- one review per booking
  business_id     uuid NOT NULL REFERENCES businesses(id),
  customer_user_id uuid NOT NULL REFERENCES users(id),
  rating          smallint NOT NULL CHECK (rating BETWEEN 1 AND 5),
  vehicle_rating  smallint CHECK (vehicle_rating BETWEEN 1 AND 5),
  service_rating  smallint CHECK (service_rating BETWEEN 1 AND 5),
  body            text CHECK (char_length(body) <= 2000),
  owner_reply     text CHECK (char_length(owner_reply) <= 1000),
  owner_replied_at timestamptz,
  status          review_status NOT NULL DEFAULT 'published',
  created_at      timestamptz NOT NULL DEFAULT now(),
  edited_at       timestamptz
);
CREATE INDEX reviews_business_idx ON reviews (business_id, created_at DESC) WHERE status = 'published';

-- Eligibility is enforced in the DB too, not only in the API.
CREATE OR REPLACE FUNCTION vg.check_review_eligibility() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE b record;
BEGIN
  SELECT status, customer_user_id, business_id, completed_at INTO b FROM bookings WHERE id = NEW.booking_id;
  IF b.status <> 'completed' THEN RAISE EXCEPTION 'REVIEW_NOT_ELIGIBLE: booking not completed' USING ERRCODE = 'check_violation'; END IF;
  IF b.customer_user_id IS DISTINCT FROM NEW.customer_user_id THEN RAISE EXCEPTION 'REVIEW_NOT_ELIGIBLE: not your booking' USING ERRCODE = 'check_violation'; END IF;
  IF b.business_id <> NEW.business_id THEN RAISE EXCEPTION 'REVIEW_NOT_ELIGIBLE: business mismatch' USING ERRCODE = 'check_violation'; END IF;
  IF b.completed_at < now() - interval '30 days' THEN RAISE EXCEPTION 'REVIEW_NOT_ELIGIBLE: window closed' USING ERRCODE = 'check_violation'; END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER reviews_eligibility BEFORE INSERT ON reviews FOR EACH ROW EXECUTE FUNCTION check_review_eligibility();

CREATE TABLE content_reports (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  target_type     report_target NOT NULL,
  target_id       uuid NOT NULL,
  reporter_user_id uuid NOT NULL REFERENCES users(id),
  reason_code     text NOT NULL,                       -- fake, abusive, wrong_info, fraud, other
  details         text,
  status          report_status NOT NULL DEFAULT 'open',
  resolved_by     uuid REFERENCES users(id),
  resolution_note text,
  created_at      timestamptz NOT NULL DEFAULT now(),
  resolved_at     timestamptz,
  UNIQUE (target_type, target_id, reporter_user_id)
);
CREATE INDEX content_reports_open_idx ON content_reports (created_at) WHERE status = 'open';

CREATE TABLE disputes (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id      uuid NOT NULL REFERENCES bookings(id),
  business_id     uuid NOT NULL REFERENCES businesses(id),
  opened_by_type  actor_type NOT NULL,
  opened_by_user_id uuid NOT NULL REFERENCES users(id),
  category        text NOT NULL,                       -- deposit_deduction, overcharge, vehicle_condition, no_show, other
  amount_disputed_paise bigint,
  status          dispute_status NOT NULL DEFAULT 'open',
  assigned_admin_id uuid REFERENCES users(id),
  outcome         text,
  created_at      timestamptz NOT NULL DEFAULT now(),
  resolved_at     timestamptz
);
CREATE TABLE dispute_messages (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  dispute_id      uuid NOT NULL REFERENCES disputes(id),
  author_user_id  uuid NOT NULL REFERENCES users(id),
  author_type     actor_type NOT NULL,
  body            text NOT NULL,
  attachment_keys text[] NOT NULL DEFAULT '{}',
  is_internal     boolean NOT NULL DEFAULT false,      -- admin-only note
  created_at      timestamptz NOT NULL DEFAULT now()
);

-- =============================================================================
-- COMMS & PLATFORM
-- =============================================================================
CREATE TABLE notifications (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id         uuid NOT NULL REFERENCES users(id),
  audience        session_audience NOT NULL,
  business_id     uuid REFERENCES businesses(id),
  type            text NOT NULL,                       -- 'booking.confirmed'
  title           text NOT NULL,
  body            text NOT NULL,
  link_path       text,
  data            jsonb NOT NULL DEFAULT '{}',
  read_at         timestamptz,
  created_at      timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX notifications_inbox_idx ON notifications (user_id, audience, created_at DESC);

CREATE TABLE notification_deliveries (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  notification_id uuid NOT NULL REFERENCES notifications(id) ON DELETE CASCADE,
  channel         notification_channel NOT NULL,
  destination_masked text NOT NULL,
  template_id     text,
  provider_message_id text,
  status          delivery_status NOT NULL DEFAULT 'queued',
  error           text,
  attempts        smallint NOT NULL DEFAULT 0,
  created_at      timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE platform_settings (
  key             text PRIMARY KEY,                    -- 'booking.max_pending_per_customer'
  value           jsonb NOT NULL,
  description     text,
  updated_by      uuid REFERENCES users(id),
  updated_at      timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE idempotency_keys (
  key             text NOT NULL,
  user_id         uuid NOT NULL REFERENCES users(id),
  route           text NOT NULL,
  request_hash    bytea NOT NULL,
  response_status smallint,
  response_body   jsonb,
  created_at      timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, key)
);

-- Append-only audit log, partitioned by month.
CREATE TABLE audit_logs (
  id              bigserial,
  occurred_at     timestamptz NOT NULL DEFAULT now(),
  actor_type      actor_type NOT NULL,
  actor_user_id   uuid,
  actor_audience  session_audience,
  business_id     uuid,
  action          text NOT NULL,                       -- 'booking.accept', 'kyc.document.view'
  entity_type     text NOT NULL,
  entity_id       uuid,
  reason          text,
  before_data     jsonb,
  after_data      jsonb,
  ip_address      inet,
  request_id      text,
  PRIMARY KEY (id, occurred_at)
) PARTITION BY RANGE (occurred_at);
CREATE TABLE audit_logs_2027_01 PARTITION OF audit_logs FOR VALUES FROM ('2027-01-01') TO ('2027-02-01');
CREATE TABLE audit_logs_default PARTITION OF audit_logs DEFAULT;  -- safety net: audit writes never fail
-- (worker creates future monthly partitions ahead of time and alerts if rows land in default)
CREATE INDEX audit_logs_entity_idx ON audit_logs (entity_type, entity_id, occurred_at DESC);
CREATE INDEX audit_logs_business_idx ON audit_logs (business_id, occurred_at DESC);

-- =============================================================================
-- ROW-LEVEL SECURITY (defence in depth; the API also authorises every call)
--
-- The API opens every request transaction with:
--   SELECT set_config('app.user_id',      $1, true),
--          set_config('app.audience',     $2, true),   -- customer|owner|system
--          set_config('app.business_ids', $3, true);   -- comma-separated memberships
-- 'true' = transaction-local, safe with connection pooling.
-- vandygo_api has NO BYPASSRLS. vandygo_admin and vandygo_worker are
-- separate roles with explicit policies / BYPASSRLS (admin access is audited
-- in the application layer).
-- =============================================================================
CREATE OR REPLACE FUNCTION vg.app_user_id() RETURNS uuid LANGUAGE sql STABLE AS
$$ SELECT nullif(current_setting('app.user_id', true), '')::uuid $$;
CREATE OR REPLACE FUNCTION vg.app_business_ids() RETURNS uuid[] LANGUAGE sql STABLE AS
$$ SELECT coalesce(string_to_array(nullif(current_setting('app.business_ids', true), ''), ',')::uuid[], '{}') $$;

-- Tenant tables: visible when business_id is in the caller's memberships.
DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'business_documents','branch_hours','branch_closures','rental_policies','rate_plans','rate_plan_rules',
    'vehicle_documents','maintenance_records','business_customers','booking_charges','booking_extensions',
    'rental_agreements','vehicle_inspections','payments','deposits','refunds','platform_commissions',
    'vehicle_occupancies','booking_status_history']
  LOOP
    EXECUTE format('ALTER TABLE vg.%I ENABLE ROW LEVEL SECURITY', t);
    EXECUTE format('ALTER TABLE vg.%I FORCE ROW LEVEL SECURITY', t);
    EXECUTE format($p$CREATE POLICY tenant_isolation ON vg.%I
                     USING (business_id = ANY (vg.app_business_ids()))
                     WITH CHECK (business_id = ANY (vg.app_business_ids()))$p$, t);
  END LOOP;
END $$;

-- Customers may READ child rows of their own bookings.
DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['booking_charges','booking_status_history','booking_extensions','rental_agreements',
                           'vehicle_inspections','payments','deposits','refunds']
  LOOP
    EXECUTE format($p$CREATE POLICY customer_read_own ON vg.%I FOR SELECT
                     USING (EXISTS (SELECT 1 FROM vg.bookings b
                                     WHERE b.id = booking_id AND b.customer_user_id = vg.app_user_id()))$p$, t);
  END LOOP;
END $$;

-- Customer-initiated commands that must write tenant rows (create booking,
-- cancel booking) run inside packages/core `withBusinessScope(businessId, reason)`,
-- which sets app.business_ids to exactly that one business for the duration of
-- the command after verifying the business is approved. This is the ONLY way a
-- customer request touches tenant tables, and it is audited. See 07 §5.3.

-- Bookings: tenant members OR the booking's customer.
ALTER TABLE bookings ENABLE ROW LEVEL SECURITY;
ALTER TABLE bookings FORCE ROW LEVEL SECURITY;
CREATE POLICY bookings_tenant   ON bookings USING (business_id = ANY (app_business_ids()));
CREATE POLICY bookings_customer ON bookings USING (customer_user_id = app_user_id());
CREATE POLICY bookings_insert   ON bookings FOR INSERT
  WITH CHECK (business_id = ANY (app_business_ids()) OR customer_user_id = app_user_id());

-- Customer KYC documents: only the customer themselves through the API role.
-- Owner access goes through a SECURITY DEFINER function that checks the
-- eligible-booking window and writes an audit row (see 07 §6).
ALTER TABLE customer_documents ENABLE ROW LEVEL SECURITY;
ALTER TABLE customer_documents FORCE ROW LEVEL SECURITY;
CREATE POLICY customer_docs_self ON customer_documents USING (user_id = app_user_id())
  WITH CHECK (user_id = app_user_id());

CREATE OR REPLACE FUNCTION vg.owner_get_customer_document(p_business_id uuid, p_booking_id uuid, p_document_id uuid)
RETURNS TABLE (storage_key text, mime_type text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = vg, public AS $$
BEGIN
  IF NOT (p_business_id = ANY (app_business_ids())) THEN
    RAISE EXCEPTION 'FORBIDDEN' USING ERRCODE = 'insufficient_privilege';
  END IF;
  RETURN QUERY
  SELECT d.storage_key, d.mime_type
    FROM customer_documents d
    JOIN bookings b ON b.customer_user_id = d.user_id
   WHERE d.id = p_document_id
     AND b.id = p_booking_id
     AND b.business_id = p_business_id
     AND d.superseded_at IS NULL
     AND (b.status IN ('pending_owner','awaiting_payment','confirmed','active')
          OR (b.status IN ('completed','cancelled','no_show')
              AND coalesce(b.completed_at, b.cancelled_at, b.updated_at) > now() - interval '30 days'));
  IF NOT FOUND THEN RAISE EXCEPTION 'KYC_ACCESS_DENIED' USING ERRCODE = 'insufficient_privilege'; END IF;
  INSERT INTO audit_logs (actor_type, actor_user_id, actor_audience, business_id, action, entity_type, entity_id)
  VALUES ('business_member', app_user_id(), 'owner', p_business_id, 'kyc.document.view', 'customer_document', p_document_id);
END $$;

-- Database roles (created by infra, shown for completeness)
-- Implemented in packages/database/migrations/0001_foundation.sql. Migrations run as the
-- database owner (Supabase: postgres). App roles are all NOBYPASSRLS; admin and jobs reach
-- tenant rows through explicit policies: CREATE POLICY platform_full ON <t> TO vandygo_admin, vandygo_worker USING (true) WITH CHECK (true);
-- CREATE ROLE vandygo_api      LOGIN NOBYPASSRLS;             -- public/customer/owner routes
-- CREATE ROLE vandygo_admin    LOGIN NOBYPASSRLS;             -- admin-api host only
-- CREATE ROLE vandygo_worker   LOGIN NOBYPASSRLS;             -- jobs
-- GRANT USAGE ON SCHEMA vg TO vandygo_api, vandygo_admin, vandygo_worker;
-- GRANT SELECT, INSERT, UPDATE ON ALL TABLES IN SCHEMA vg TO vandygo_api;
-- REVOKE UPDATE, DELETE ON audit_logs FROM vandygo_api, vandygo_admin, vandygo_worker;  -- append-only
-- REVOKE DELETE ON ALL TABLES IN SCHEMA vg FROM vandygo_api;                             -- no hard deletes from API

-- =============================================================================
-- SEED (reference data for launch)
-- =============================================================================
INSERT INTO cities (slug, name, state, center, default_radius_m, is_live) VALUES
  ('pondicherry', 'Pondicherry', 'Puducherry', ST_GeogFromText('POINT(79.8083 11.9416)'), 20000, true);

INSERT INTO localities (city_id, slug, name, center)
SELECT c.id, v.slug, v.name, ST_GeogFromText(v.pt)
  FROM cities c,
       (VALUES ('white-town', 'White Town',       'POINT(79.8350 11.9340)'),
               ('heritage-town','Heritage Town',  'POINT(79.8290 11.9330)'),
               ('mission-street','Mission Street','POINT(79.8300 11.9370)'),
               ('bus-stand',  'New Bus Stand',    'POINT(79.8200 11.9370)'),
               ('lawspet',    'Lawspet',          'POINT(79.8180 11.9580)'),
               ('auroville',  'Auroville',        'POINT(79.8100 12.0070)'),
               ('villianur',  'Villianur',        'POINT(79.7600 11.9200)'),
               ('serenity-beach','Serenity Beach','POINT(79.8530 11.9870)')) AS v(slug, name, pt)
 WHERE c.slug = 'pondicherry';
-- Coordinates are approximate seed values; verify on a map before launch.

INSERT INTO vehicle_categories (slug, name, min_driver_age, required_licence_classes, sort_order) VALUES
  ('scooter',    'Scooter',          18, '{MCWOG,MCWG}', 1),
  ('ev_scooter', 'Electric scooter', 18, '{MCWOG,MCWG}', 2),
  ('bike',       'Motorbike',        18, '{MCWG}',       3),
  ('car',        'Car',              21, '{LMV}',        4);

INSERT INTO platform_settings (key, value, description) VALUES
  ('booking.max_pending_per_customer', '3',   'R-13'),
  ('booking.short_notice_hours',       '6',   'Pickup within N hours uses short-notice SLA'),
  ('booking.short_notice_sla_minutes', '15',  'R-04'),
  ('review.window_days',               '30',  'R-10'),
  ('kyc.owner_access_days_after_end',  '30',  'KYC eligibility window');
