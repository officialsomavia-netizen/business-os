# Supabase development foundation

This directory contains the first PostgreSQL migration and integration tests for Business OS.

## Prerequisites
- Docker Desktop / Docker Engine
- Supabase CLI
- Node.js is not required to apply the database migration itself.

## Local database
From the repository root:

```bash
supabase start
supabase db reset
supabase status
```

The migration is applied from `supabase/migrations/`. Do not create or edit production schema manually in the dashboard; commit every schema change as a migration.

## What this migration establishes
- Tenant, membership, service, staff, staff-skill, customer and appointment tables.
- Composite tenant-aware foreign keys for core business records.
- Row Level Security policies based on active membership and authenticated identity.
- A first-tenant onboarding function that creates the caller as owner.
- Transaction-scoped booking serialization per tenant.
- Six-hour protein start-to-start gap across all employees.
- Staff overlap and configurable salon concurrent-client capacity checks.
- Append-only audit event table.

## Tests
GitHub Actions runs the migration against a disposable PostgreSQL 16 database using a minimal Supabase Auth shim. It verifies basic cross-tenant read/write denial, tenant bootstrap, protein spacing and capacity behavior.

Local equivalent (after starting a local Supabase stack) can be run with:

```bash
supabase db reset
```

The dedicated SQL test file is also available at `supabase/tests/rls_and_booking.sql`; it expects a disposable database and must never be run against real customer data.

## Current limitations — not pilot-ready yet
- The schema is an initial foundation, not the full authorization matrix.
- Appointment validation does not yet enforce business opening hours, staff service skills or holiday schedules.
- The application/API layer, UI, invitation flow, secure account recovery, full audit-event write path and production secret handling are not yet implemented.
- Concurrent race tests using two independent sessions are still required.
- No production Supabase project or customer data has been provisioned.
- Do not expose a local stack or use this migration with real customer data until the remaining security and acceptance gates pass.
