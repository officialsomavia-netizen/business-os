# Architecture assessment — legacy V2

## Executive assessment
V2 is a useful local proof of core salon workflows and booking rules. It is not a deployable multi-tenant SaaS foundation. The correct next move is to preserve it as a reference implementation, extract and specify the domain rules, then build a production-shaped application with explicit tenant isolation, authorization, durable background jobs and a deployment model.

## What is already useful
- Python standard-library application with a small, inspectable codebase.
- SQLite persistence and a simple HTTP API.
- Owner login, password hashing with PBKDF2-HMAC-SHA256, expiring bearer sessions and basic failed-login throttling.
- Tenant identifiers on the main business tables and tenant-scoped helper lookups.
- Appointment creation/editing, service/staff skills, customer records and status changes.
- Salon capacity and employee overlap checks.
- Confirmed salon-wide protein rule: start-to-start gap of 6 hours across employees, excluding cancelled appointments.
- Booking writes use `BEGIN IMMEDIATE` in the appointment save path to serialize SQLite writers.
- Owner override requires a reason and records an audit event.
- Audit update/delete protection through SQLite triggers.
- Mock reminder records and a 15-test legacy test suite.

## Important gaps and risks to address before public deployment
1. **Database integrity:** the current schema has few/no declared foreign keys and lacks a comprehensive set of database constraints and indexes. Application checks alone are not enough for durable integrity.
2. **Tenant isolation:** tenant IDs exist, but that alone does not prove isolation. Every read, write, join, mutation, background job and export must be tenant-scoped and authorization-tested. Review every endpoint before migration.
3. **Authorization model:** the legacy app is owner-centric. Staff roles, granular permissions, account lifecycle, invitations and secure recovery are not complete.
4. **Sessions and web security:** bearer tokens are stored in the sessions table; session revocation, secure cookie strategy, CSRF protections, CORS policy, rate limits across workers and security headers need a deliberate design. Do not expose the legacy HTTP server publicly.
5. **Concurrency:** SQLite's write lock is adequate for a local prototype, but production booking needs database-level transactional guarantees under concurrent requests and a tested strategy for capacity and protein constraints.
6. **Time handling:** local timestamps and a tenant timezone setting exist, but production needs a consistent UTC storage policy, explicit salon-local conversion, DST tests and validation of opening-hour boundaries.
7. **Background work:** reminders are simulated. A durable worker, retry policy, deduplication, delivery state machine, provider webhooks and dead-letter handling are not implemented.
8. **AI and inbox:** conversation inbox, human takeover, AI tools, message history, consent and provider integrations are not implemented.
9. **Operations:** no production deployment configuration, HTTPS, secrets management, automated backups, restore drills, monitoring, alerting or migration pipeline.
10. **Product completeness:** calendar, staff login management, inventory, finance, invoices and advanced reporting are not implemented.

## Domain invariants to preserve
- Protein appointments: minimum 6 hours between start times for any two non-cancelled protein appointments in the same tenant, independent of staff.
- The rule is start-to-start, not end-to-start.
- Enforce on create and reschedule in a single database transaction; concurrent requests must not bypass it.
- Cancelled appointments do not block a new protein booking.
- Protein duration must be between 120 and 240 minutes.
- Ordinary services are not subject to the protein gap.
- A salon may allow two concurrent clients subject to the configured capacity and service-specific restrictions.
- Backend is authoritative for price, service duration, staff eligibility, opening hours and availability.
- Overrides must be permission-gated, reasoned and immutable in the audit trail.

## Target SaaS boundaries
- **Web client:** responsive RTL-first owner/staff workspace; no business rules trusted to the browser.
- **Application API:** tenant-aware use cases for appointments, customers, staff, services, conversations, messages, reminders and reporting.
- **Identity and authorization:** tenant membership, roles and explicit permissions; secure sessions and account lifecycle.
- **Relational database:** PostgreSQL-class transactional store with tenant-scoped keys, foreign keys, unique constraints, indexes and tested transaction semantics.
- **Background jobs:** durable scheduling and retry for reminders, provider events and asynchronous AI tasks.
- **Integration adapters:** WhatsApp Business Platform and future channels behind provider-independent interfaces.
- **AI orchestration:** model may classify intent and propose tool calls; deterministic backend validates and executes actions. AI must not access the database directly.
- **Audit and observability:** append-only business audit events, operational logs, metrics and alerts without leaking customer secrets.

## Suggested tenant-aware data model
Use UUID primary keys and tenant-scoped uniqueness where appropriate:
- tenants
- users
- memberships (user_id, tenant_id, role, status)
- sessions / refresh tokens
- services and service resources
- staff and staff skills
- customers and customer consent/preferences
- appointments and appointment events
- conversations, messages and channel identities
- reminder jobs and delivery attempts
- audit events
- later: products, stock movements, sales, expenses, invoices and subscriptions

For tenant-owned entities, prefer composite constraints such as `UNIQUE (tenant_id, id)` and composite foreign keys that include `tenant_id`, or an equivalent rigorously enforced policy. Do not rely only on a tenant_id column in application code. Evaluate PostgreSQL Row-Level Security as defense in depth, not as a substitute for authorization tests.

## Migration recommendation
Do not perform an in-place conversion of V2 or point a new application at its SQLite database. Build a new schema and migration/import tool. Import only validated tenant data after schema mapping, duplicate checks, phone normalization, timezone interpretation and a tested rollback/export plan. Keep the V2 archive read-only as the reference until the new system passes parity tests.
