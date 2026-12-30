# Business OS

Multi-tenant Business Operations SaaS. The first pilot is a hair salon; the product is not salon-specific.

## Repository policy
- `main` is protected by process: do not develop directly on it.
- Baseline and implementation work happens on feature branches and is reviewed before merge.
- The original Phase 2 SQLite application is preserved unchanged at `legacy/v2/business-os-v2.zip`.
- See `docs/BASELINE.md`, `docs/ARCHITECTURE_ASSESSMENT.md`, and `docs/ROADMAP.md`.

## Product direction
A multi-tenant operations platform with booking, customer and staff management, an omnichannel conversation inbox, AI-assisted reception, reminders, owner dashboard, and later inventory, sales, expenses, invoices and operational intelligence.

## Current engineering status
The legacy V2 is a local Python/SQLite prototype, not a production SaaS. Its existing tests are a historical baseline only; they do not establish production security or deployment readiness. Do not expose it to the public internet.

## Non-negotiable booking rule
Protein-treatment appointments must start at least 6 hours apart across the entire salon, regardless of employee. This is start-to-start, excludes cancelled appointments, and must be enforced transactionally by the backend on create and reschedule.

## Pilot configuration
The first pilot is Salon Nahila. Business configuration and customer data must be tenant-scoped, configurable and never hard-coded as product-wide assumptions. The confirmed salon hours are 12:00–23:00; the protein rule above is fixed. Other operational settings remain configurable.

## Development principles
- Backend is the source of truth; AI never invents prices, availability or booking outcomes.
- Tenant isolation and authorization are enforced server-side.
- Database constraints and transactions protect booking integrity.
- External messaging and model providers are behind adapters; develop with mock mode first.
- Preserve data portability, auditability, consent and transparent usage costs.
