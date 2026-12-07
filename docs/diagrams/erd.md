# Entity Relationship Diagram

The source of truth is [../05-database-schema.sql](../05-database-schema.sql). The diagrams are split by domain for readability. Only key columns are shown.

## 1. Identity, business and catalog

```mermaid
erDiagram
  users {
    uuid id PK
    text phone_e164 UK
    citext email UK
    user_status status
  }
  auth_sessions {
    uuid id PK
    uuid user_id FK
    session_audience audience
    bytea token_hash UK
  }
  platform_admins {
    uuid user_id PK,FK
    admin_role role
  }
  businesses {
    uuid id PK
    text slug UK
    business_status status
    numeric rating_avg
  }
  business_members {
    uuid id PK
    uuid business_id FK
    uuid user_id FK
    member_role role
  }
  business_documents {
    uuid id PK
    uuid business_id FK
    business_doc_type doc_type
    doc_review_status review_status
  }
  business_verification_reviews {
    uuid id PK
    uuid business_id FK
    business_status decision
  }
  branches {
    uuid id PK
    uuid business_id FK
    uuid city_id FK
    geography location
  }
  cities { uuid id PK
    text slug UK }
  localities { uuid id PK
    uuid city_id FK }
  vehicle_categories { uuid id PK
    text slug UK }
  vehicle_brands { uuid id PK }
  vehicle_models { uuid id PK
    uuid brand_id FK
    uuid category_id FK }

  users ||--o{ auth_sessions : has
  users ||--o| platform_admins : "may be"
  users ||--o{ business_members : "member of"
  businesses ||--o{ business_members : has
  businesses ||--o{ business_documents : uploads
  businesses ||--o{ business_verification_reviews : "reviewed in"
  businesses ||--o{ branches : operates
  cities ||--o{ branches : "located in"
  cities ||--o{ localities : contains
  vehicle_brands ||--o{ vehicle_models : makes
  vehicle_categories ||--o{ vehicle_models : classifies
```

## 2. Fleet and availability

```mermaid
erDiagram
  businesses ||--o{ rate_plans : defines
  rate_plans ||--o{ rate_plan_rules : "adjusted by"
  businesses ||--o{ rental_policies : defines
  rental_policies ||--o{ rate_plans : "applies to"
  branches ||--o{ vehicles : houses
  vehicle_models ||--o{ vehicles : "model of"
  rate_plans ||--o{ vehicles : prices
  vehicles ||--o{ vehicle_images : shows
  vehicles ||--o{ vehicle_documents : "documented by"
  vehicles ||--o{ maintenance_records : "serviced in"
  vehicles ||--o{ vehicle_occupancies : "occupied by"
  maintenance_records ||--o| vehicle_occupancies : blocks
  bookings ||--o{ vehicle_occupancies : "holds (≤1 live)"

  vehicles {
    uuid id PK
    uuid branch_id FK
    uuid model_id FK
    uuid rate_plan_id FK
    text registration_number "UK among non-archived"
    vehicle_status status
  }
  vehicle_occupancies {
    uuid id PK
    uuid vehicle_id FK
    occupancy_kind kind
    uuid booking_id FK
    tstzrange period "EXCLUDE (vehicle_id =, period &&) WHERE released_at IS NULL"
    timestamptz hold_expires_at
    timestamptz released_at
  }
  rate_plans {
    uuid id PK
    bigint daily_price_paise
    bigint deposit_paise
  }
```

## 3. Bookings, money and trust

```mermaid
erDiagram
  users ||--o| customer_profiles : has
  users ||--o{ customer_documents : uploads
  businesses ||--o{ business_customers : knows
  users |o--o{ business_customers : "linked (null = walk-in)"
  business_customers ||--o{ bookings : places
  vehicles ||--o{ bookings : "allocated to"
  bookings ||--o{ booking_status_history : logs
  bookings ||--o{ booking_charges : itemises
  bookings ||--o{ booking_extensions : extends
  bookings ||--o| rental_agreements : "governed by"
  bookings ||--o{ vehicle_inspections : "pickup/return"
  bookings ||--o{ payments : receives
  bookings ||--o| deposits : secures
  bookings ||--o{ refunds : returns
  payments ||--o{ refunds : "refunded by"
  bookings ||--o| platform_commissions : accrues
  commission_plans ||--o{ platform_commissions : rates
  commission_plans ||--o{ business_commission_assignments : assigned
  businesses ||--o{ business_commission_assignments : on
  platform_invoices ||--o{ platform_commissions : bills
  bookings ||--o| reviews : "reviewed (1:1)"
  bookings ||--o{ disputes : "disputed in"
  disputes ||--o{ dispute_messages : thread

  bookings {
    uuid id PK
    text code UK
    uuid business_id FK
    uuid vehicle_id FK
    booking_status status
    tstzrange rental_period
    jsonb pricing_snapshot
    jsonb policy_snapshot
    bigint grand_total_paise
  }
  deposits {
    uuid booking_id PK,FK
    bigint collected_paise
    bigint deducted_paise
    bigint refunded_paise
  }
  reviews {
    uuid id PK
    uuid booking_id UK
    smallint rating
  }
```
