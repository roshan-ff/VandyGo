-- 0001 · Roles, schema, enums, helper functions, identity root and catalog
-- Source of truth: docs/05-database-schema.sql. Auth tables (sessions, OTP, TOTP)
-- arrive in M1 with the Better Auth adapter (VG-011), so they are not created here.

-- ---------------------------------------------------------------------------
-- Application roles (least privilege; docs/07 §5).
-- Created WITHOUT passwords: set them once per environment from the SQL editor:
--   ALTER ROLE vandygo_api PASSWORD '...';
-- None of them has BYPASSRLS. Admin and jobs access to tenant tables is granted
-- by explicit `platform_full` policies (TO vandygo_admin, vandygo_worker) on each
-- RLS table, which keeps every access path visible in the schema.
-- ---------------------------------------------------------------------------
DO $$
DECLARE r text;
BEGIN
  FOREACH r IN ARRAY ARRAY['vandygo_api', 'vandygo_admin', 'vandygo_worker'] LOOP
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = r) THEN
      EXECUTE format('CREATE ROLE %I LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOBYPASSRLS', r);
    END IF;
  END LOOP;
END $$;

ALTER ROLE vandygo_api    SET statement_timeout = '5s';
ALTER ROLE vandygo_admin  SET statement_timeout = '15s';
ALTER ROLE vandygo_worker SET statement_timeout = '60s';
ALTER ROLE vandygo_api    SET idle_in_transaction_session_timeout = '10s';
ALTER ROLE vandygo_admin  SET idle_in_transaction_session_timeout = '30s';
ALTER ROLE vandygo_worker SET idle_in_transaction_session_timeout = '60s';
ALTER ROLE vandygo_api    SET search_path = vg, extensions, public;
ALTER ROLE vandygo_admin  SET search_path = vg, extensions, public;
ALTER ROLE vandygo_worker SET search_path = vg, extensions, public;

-- ---------------------------------------------------------------------------
-- Schema and privileges
-- ---------------------------------------------------------------------------
CREATE SCHEMA IF NOT EXISTS vg;
REVOKE ALL ON SCHEMA vg FROM PUBLIC;
GRANT USAGE ON SCHEMA vg TO vandygo_api, vandygo_admin, vandygo_worker;
GRANT USAGE ON SCHEMA extensions TO vandygo_api, vandygo_admin, vandygo_worker;

-- Supabase's Data API roles must never see schema vg (we disable the Data API too).
DO $$
DECLARE r text;
BEGIN
  FOREACH r IN ARRAY ARRAY['anon', 'authenticated'] LOOP
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = r) THEN
      EXECUTE format('REVOKE ALL ON SCHEMA vg FROM %I', r);
      EXECUTE format('ALTER DEFAULT PRIVILEGES IN SCHEMA vg REVOKE ALL ON TABLES FROM %I', r);
      EXECUTE format('ALTER DEFAULT PRIVILEGES IN SCHEMA vg REVOKE ALL ON FUNCTIONS FROM %I', r);
      EXECUTE format('ALTER DEFAULT PRIVILEGES IN SCHEMA vg REVOKE ALL ON SEQUENCES FROM %I', r);
    END IF;
  END LOOP;
END $$;

-- Future tables: read/insert/update for app roles. DELETE is granted per table
-- where a hard delete is legitimate; most tables use archived_at/deleted_at.
ALTER DEFAULT PRIVILEGES IN SCHEMA vg
  GRANT SELECT, INSERT, UPDATE ON TABLES TO vandygo_api, vandygo_admin, vandygo_worker;
ALTER DEFAULT PRIVILEGES IN SCHEMA vg
  GRANT USAGE, SELECT ON SEQUENCES TO vandygo_api, vandygo_admin, vandygo_worker;
ALTER DEFAULT PRIVILEGES IN SCHEMA vg
  GRANT EXECUTE ON FUNCTIONS TO vandygo_api, vandygo_admin, vandygo_worker;

SET search_path = vg, extensions, public;

-- ---------------------------------------------------------------------------
-- Enumerations (all of them, so later migrations only add tables)
-- ---------------------------------------------------------------------------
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

-- ---------------------------------------------------------------------------
-- Helper functions
-- ---------------------------------------------------------------------------
CREATE FUNCTION vg.touch_updated_at() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN NEW.updated_at := now(); RETURN NEW; END $$;

-- Request context, set by the API per transaction with set_config(..., true).
-- Transaction-local, so it is safe behind the Supavisor transaction pooler.
CREATE FUNCTION vg.app_user_id() RETURNS uuid LANGUAGE sql STABLE AS
$$ SELECT nullif(current_setting('app.user_id', true), '')::uuid $$;

CREATE FUNCTION vg.app_audience() RETURNS text LANGUAGE sql STABLE AS
$$ SELECT nullif(current_setting('app.audience', true), '') $$;

CREATE FUNCTION vg.app_business_ids() RETURNS uuid[] LANGUAGE sql STABLE AS
$$ SELECT coalesce(string_to_array(nullif(current_setting('app.business_ids', true), ''), ',')::uuid[], '{}') $$;

-- ---------------------------------------------------------------------------
-- Identity root
-- ---------------------------------------------------------------------------
CREATE TABLE users (
  id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  phone_e164        text UNIQUE,
  phone_verified_at timestamptz,
  email             citext UNIQUE,
  email_verified_at timestamptz,
  display_name      text,
  status            user_status NOT NULL DEFAULT 'active',
  locale            text NOT NULL DEFAULT 'en-IN',
  created_at        timestamptz NOT NULL DEFAULT now(),
  updated_at        timestamptz NOT NULL DEFAULT now(),
  deleted_at        timestamptz,
  CONSTRAINT users_contact_present CHECK (phone_e164 IS NOT NULL OR email IS NOT NULL),
  CONSTRAINT users_phone_format CHECK (phone_e164 IS NULL OR phone_e164 ~ '^\+[1-9][0-9]{7,14}$')
);
CREATE TRIGGER users_touch BEFORE UPDATE ON users FOR EACH ROW EXECUTE FUNCTION touch_updated_at();

CREATE TABLE platform_admins (
  user_id    uuid PRIMARY KEY REFERENCES users(id),
  role       admin_role NOT NULL,
  is_active  boolean NOT NULL DEFAULT true,
  created_by uuid REFERENCES users(id),
  created_at timestamptz NOT NULL DEFAULT now()
);
-- Only the admin host manages admins.
REVOKE INSERT, UPDATE ON platform_admins FROM vandygo_api, vandygo_worker;

-- ---------------------------------------------------------------------------
-- Catalog (platform-managed reference data; read-only for the public API)
-- ---------------------------------------------------------------------------
CREATE TABLE cities (
  id               uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  slug             text NOT NULL UNIQUE,
  name             text NOT NULL,
  state            text NOT NULL,
  timezone         text NOT NULL DEFAULT 'Asia/Kolkata',
  center           geography(Point, 4326) NOT NULL,
  default_radius_m integer NOT NULL DEFAULT 15000,
  is_live          boolean NOT NULL DEFAULT false,
  created_at       timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE localities (
  id        uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  city_id   uuid NOT NULL REFERENCES cities(id),
  slug      text NOT NULL,
  name      text NOT NULL,
  center    geography(Point, 4326) NOT NULL,
  boundary  geography(MultiPolygon, 4326),
  is_active boolean NOT NULL DEFAULT true,
  UNIQUE (city_id, slug)
);
CREATE INDEX localities_center_gix ON localities USING gist (center);

CREATE TABLE vehicle_categories (
  id                       uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  slug                     text NOT NULL UNIQUE,
  name                     text NOT NULL,
  min_driver_age           smallint NOT NULL DEFAULT 18,
  required_licence_classes text[] NOT NULL DEFAULT '{}',
  sort_order               smallint NOT NULL DEFAULT 0,
  is_active                boolean NOT NULL DEFAULT true
);

CREATE TABLE vehicle_brands (
  id        uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  slug      text NOT NULL UNIQUE,
  name      text NOT NULL,
  is_active boolean NOT NULL DEFAULT true
);

CREATE TABLE vehicle_models (
  id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  brand_id          uuid NOT NULL REFERENCES vehicle_brands(id),
  category_id       uuid NOT NULL REFERENCES vehicle_categories(id),
  slug              text NOT NULL,
  name              text NOT NULL,
  fuel              fuel_type NOT NULL,
  transmission      transmission_type NOT NULL,
  seats             smallint NOT NULL CHECK (seats BETWEEN 1 AND 15),
  engine_cc         smallint,
  default_image_key text,
  is_active         boolean NOT NULL DEFAULT true,
  UNIQUE (brand_id, slug)
);
CREATE INDEX vehicle_models_category_idx ON vehicle_models (category_id);

REVOKE INSERT, UPDATE ON cities, localities, vehicle_categories, vehicle_brands, vehicle_models
  FROM vandygo_api, vandygo_worker;
