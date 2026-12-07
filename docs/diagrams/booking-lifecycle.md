# Booking Lifecycle Diagrams

Full rules are in [../12-booking-and-availability-engine.md](../12-booking-and-availability-engine.md).

## 1. State machine

```mermaid
stateDiagram-v2
  direction LR
  [*] --> pending_owner: request mode
  [*] --> confirmed: instant (no advance)
  [*] --> awaiting_payment: instant + advance (P2)

  pending_owner --> confirmed: owner accepts
  pending_owner --> awaiting_payment: owner accepts + advance (P2)
  pending_owner --> rejected: owner rejects
  pending_owner --> expired: respond_by passed
  pending_owner --> cancelled: customer cancels

  awaiting_payment --> confirmed: payment captured
  awaiting_payment --> expired: payment_due_by passed
  awaiting_payment --> cancelled: customer cancels

  confirmed --> active: pickup recorded
  confirmed --> cancelled: customer / owner / admin
  confirmed --> no_show: grace passed

  active --> completed: return recorded & settled

  completed --> [*]
  rejected --> [*]
  expired --> [*]
  cancelled --> [*]
  no_show --> [*]
```

## 2. Occupancy over the lifecycle (one unit)

```mermaid
flowchart LR
  A[Create booking] -->|INSERT occupancy<br/>hold_expires_at = respond_by| H{{Live hold}}
  H -->|accept: hold_expires_at = NULL| F{{Live firm}}
  H -->|reject / cancel / expire:<br/>released_at = now| R[(Released)]
  F -->|extend: UPDATE period<br/>exclusion re-checked| F
  F -->|reassign: UPDATE vehicle_id<br/>exclusion re-checked| F
  F -->|cancel / no-show| R
  F -->|return: shrink to actual + buffer| D{{Live until buffer ends}}
  D -->|time passes| P[(Effectively free)]
```

## 3. Concurrent booking race (exclusion constraint)

```mermaid
sequenceDiagram
  autonumber
  participant C1 as Customer 1
  participant C2 as Customer 2
  participant API
  participant PG as PostgreSQL
  par
    C1->>API: POST /me/bookings (unit U, 15–17 Jan)
    API->>PG: T1 BEGIN; INSERT occupancy(U, [15,17))
    PG-->>API: T1 row inserted (uncommitted)
  and
    C2->>API: POST /me/bookings (unit U, 16–18 Jan)
    API->>PG: T2 BEGIN; INSERT occupancy(U, [16,18))
    Note over PG: T2 blocks: waits for T1 (potential conflict)
  end
  API->>PG: T1 COMMIT
  PG-->>API: T2 ERROR 23P01 exclusion_violation
  API->>PG: T2 ROLLBACK TO SAVEPOINT; try next unit…
  API-->>C1: 201 Created (confirmed / pending_owner)
  API-->>C2: 409 VEHICLE_UNAVAILABLE + alternatives
```

## 4. Request-mode timeline

```mermaid
sequenceDiagram
  participant C as Customer
  participant API
  participant W as Worker
  participant O as Owner
  C->>API: submit request (14:00)
  API-->>C: pending_owner, respond_by 15:00
  API->>W: enqueue notify(owner) + expire job @15:00
  W->>O: SMS "New request, respond by 3:00 pm"
  W->>O: 14:45 reminder
  alt owner accepts by 15:00
    O->>API: accept
    API-->>C: confirmed
  else no response
    W->>API: 15:00 expire job → status expired, occupancy released
    W->>C: "Shop didn't respond; here are alternatives"
  end
```

## 5. Return and settlement

```mermaid
flowchart TD
  S[Active booking] --> I[Record return inspection<br/>odometer · fuel · photos]
  I --> C[Server computes extra km + late fee]
  C --> X[Owner adds fuel / damage / cleaning with evidence]
  X --> SUM[Settlement summary:<br/>charges − paid → balance<br/>deposit held − deductions → refund due]
  SUM --> P[Record payments + deposit refund]
  P --> TX[(One transaction:<br/>status=completed · shrink occupancy ·<br/>accrue commission · enqueue notifications)]
  TX --> N[Customer gets summary + review invite]
```
