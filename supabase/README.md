# Supabase development foundation

This directory contains the PostgreSQL schema, trusted booking commands, and disposable-database integration tests for the Business OS foundation.

## Prerequisites

- Docker Desktop / Docker Engine
- Supabase CLI

## Local database

From the repository root:

```bash
supabase start
supabase db reset
supabase status
```

Migrations are applied in filename order from `supabase/migrations/`. Treat migrations as the source of truth; do not make undocumented production schema changes in the dashboard.

## Foundation guarantees

- Tenant-scoped core records with composite tenant-aware foreign keys.
- Row Level Security based on active membership and `auth.uid()`.
- First-tenant onboarding creates the authenticated caller as owner.
- Booking writes are exposed through `create_booking`, `reschedule_booking`, and `cancel_booking` RPCs.
- Authenticated clients cannot directly insert, update, or delete appointment rows or directly append audit events.
- Fixed service prices and ordinary service durations are derived from the database service record.
- Variable/starting-at prices require an owner or manager quote; starting-at quotes cannot be below the configured floor.
- Protein duration is bounded to 120–240 minutes and protein starts must be at least six hours apart across the entire tenant, regardless of employee.
- Staff must be active; where a service has explicit skill assignments, only assigned staff can perform it.
- Tenant members can read/create/update customer records; only owners and managers can delete customer records, protecting client history from accidental staff deletion.
- Business hours, salon capacity, and same-staff overlap are enforced in the database.
- Booking creation, rescheduling, cancellation, and explicit completion write append-only audit events in the same transaction.
- Completion is a dedicated RPC: owners/managers can complete tenant bookings; staff can complete only bookings assigned to their linked staff profile.
- Database insert/update guards independently enforce staff scope: staff can create bookings only for their linked profile, cannot cancel or reschedule, and can complete only their assigned bookings. These guards also apply inside SECURITY DEFINER RPCs.
- A tenant cannot lose its final active owner through membership deletion, demotion, or suspension.
- Booking validation takes a transaction-scoped per-tenant advisory lock to serialize competing writes.

## Integration tests

GitHub Actions applies every migration to a disposable PostgreSQL 16 instance with a minimal Supabase Auth shim, then runs `supabase/tests/rls_and_booking.sql`. Tests cover tenant read/write isolation, direct-write denial, server-derived prices/durations, protein spacing and rescheduling, capacity, cancellations, business hours, staff eligibility, pricing boundaries, audit writes, tenant bootstrap, and staff denial tests for cross-staff booking creation, cancel and reschedule, plus assigned-only completion and staff denial of customer deletion.

Run the same disposable SQL test manually only against a throwaway PostgreSQL database after applying the migrations:

```bash
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/rls_and_booking.sql
```

Never run this fixture test against real customer data.

## Explicit non-goals / remaining production gates

This phase is the database foundation, not the complete SaaS or a production deployment. The API/UI, invitation and recovery flows, full role matrix, staff self-service permissions, concurrency tests with independent database sessions, backup/restore drill, monitoring, and production secret configuration remain separate gates. Do not onboard real customers or store production personal data until those gates are completed and reviewed.
