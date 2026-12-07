/**
 * Drizzle mirror of the SQL migrations (the migrations are the source of truth).
 * A drift test (schema.int.test.ts) fails if a column here does not exist in the database
 * or the reverse.
 */
import { sql } from 'drizzle-orm';
import {
  boolean,
  index,
  integer,
  pgSchema,
  smallint,
  text,
  timestamp,
  unique,
  uuid,
} from 'drizzle-orm/pg-core';
import { citext, geographyMultiPolygon, geographyPoint } from './types';

export const vg = pgSchema('vg');

export const userStatus = vg.enum('user_status', ['active', 'suspended', 'deleted']);
export const adminRole = vg.enum('admin_role', ['super_admin', 'operations', 'support', 'finance']);
export const fuelType = vg.enum('fuel_type', ['petrol', 'diesel', 'electric', 'cng', 'hybrid']);
export const transmissionType = vg.enum('transmission_type', ['manual', 'automatic']);

const tstz = (name: string) => timestamp(name, { withTimezone: true, mode: 'date' });

export const users = vg.table('users', {
  id: uuid('id').primaryKey().defaultRandom(),
  phoneE164: text('phone_e164').unique(),
  phoneVerifiedAt: tstz('phone_verified_at'),
  email: citext('email').unique(),
  emailVerifiedAt: tstz('email_verified_at'),
  displayName: text('display_name'),
  status: userStatus('status').notNull().default('active'),
  locale: text('locale').notNull().default('en-IN'),
  createdAt: tstz('created_at').notNull().defaultNow(),
  updatedAt: tstz('updated_at').notNull().defaultNow(),
  deletedAt: tstz('deleted_at'),
});

export const platformAdmins = vg.table('platform_admins', {
  userId: uuid('user_id')
    .primaryKey()
    .references(() => users.id),
  role: adminRole('role').notNull(),
  isActive: boolean('is_active').notNull().default(true),
  createdBy: uuid('created_by').references(() => users.id),
  createdAt: tstz('created_at').notNull().defaultNow(),
});

export const cities = vg.table('cities', {
  id: uuid('id').primaryKey().defaultRandom(),
  slug: text('slug').notNull().unique(),
  name: text('name').notNull(),
  state: text('state').notNull(),
  timezone: text('timezone').notNull().default('Asia/Kolkata'),
  center: geographyPoint('center').notNull(),
  defaultRadiusM: integer('default_radius_m').notNull().default(15000),
  isLive: boolean('is_live').notNull().default(false),
  createdAt: tstz('created_at').notNull().defaultNow(),
});

export const localities = vg.table(
  'localities',
  {
    id: uuid('id').primaryKey().defaultRandom(),
    cityId: uuid('city_id')
      .notNull()
      .references(() => cities.id),
    slug: text('slug').notNull(),
    name: text('name').notNull(),
    center: geographyPoint('center').notNull(),
    boundary: geographyMultiPolygon('boundary'),
    isActive: boolean('is_active').notNull().default(true),
  },
  (t) => [unique().on(t.cityId, t.slug), index('localities_center_gix').using('gist', t.center)],
);

export const vehicleCategories = vg.table('vehicle_categories', {
  id: uuid('id').primaryKey().defaultRandom(),
  slug: text('slug').notNull().unique(),
  name: text('name').notNull(),
  minDriverAge: smallint('min_driver_age').notNull().default(18),
  requiredLicenceClasses: text('required_licence_classes')
    .array()
    .notNull()
    .default(sql`'{}'`),
  sortOrder: smallint('sort_order').notNull().default(0),
  isActive: boolean('is_active').notNull().default(true),
});

export const vehicleBrands = vg.table('vehicle_brands', {
  id: uuid('id').primaryKey().defaultRandom(),
  slug: text('slug').notNull().unique(),
  name: text('name').notNull(),
  isActive: boolean('is_active').notNull().default(true),
});

export const vehicleModels = vg.table(
  'vehicle_models',
  {
    id: uuid('id').primaryKey().defaultRandom(),
    brandId: uuid('brand_id')
      .notNull()
      .references(() => vehicleBrands.id),
    categoryId: uuid('category_id')
      .notNull()
      .references(() => vehicleCategories.id),
    slug: text('slug').notNull(),
    name: text('name').notNull(),
    fuel: fuelType('fuel').notNull(),
    transmission: transmissionType('transmission').notNull(),
    seats: smallint('seats').notNull(),
    engineCc: smallint('engine_cc'),
    defaultImageKey: text('default_image_key'),
    isActive: boolean('is_active').notNull().default(true),
  },
  (t) => [unique().on(t.brandId, t.slug), index('vehicle_models_category_idx').on(t.categoryId)],
);
