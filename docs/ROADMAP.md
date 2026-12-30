# Product and engineering roadmap
The product remains a multi-tenant Business OS, not a salon-specific bot.

## Phase 0 — baseline and safety
- [x] Preserve V2, document architecture and add legacy regression CI.

## Phase 1 — SaaS database foundation
- [x] Tenant-aware PostgreSQL schema, RLS, booking invariants and concurrency test.
- [x] Append-only booking audit events and last-owner protection.

## Phase 2 — operations workspace
- [x] Auth, tenant onboarding, hours, invitations, dashboard and basic operations UI.
- [x] Booking API and authoritative availability engine.
- [x] Customer, service, staff, inventory, sales and expense management surfaces.
- [x] Inbox and human takeover controls.

## Phase 3 — receptionist and communications
- [x] Tool-calling AI receptionist, safe booking command, variable-price escalation and human takeover guard.
- [x] Signed WhatsApp webhook, idempotent inbound ingestion and delivery receipts.
- [x] Durable outbound/reminder/AI retry workers.
- [ ] Live provider deployment, scheduling, end-to-end Meta tests and delivery reconciliation.
- [ ] Rich media, templates, Instagram and full conversation analytics.

## Phase 4 — Salon Nahila pilot
- [ ] Verify actual weekly closure, service catalogue, staff skills, prices and consent policies with owner.
- [ ] Synthetic-data acceptance tests and operational training.
- [ ] Live pilot only after security/privacy/backup gates.

## Phase 5 — commercial SaaS
- [ ] Billing, subscriptions, tenant lifecycle, usage metering, monitoring, incident response and portability.
- [ ] Onboarding/migration tooling and multi-location support.

## Phase 6 — advanced operations
- [ ] Supplier purchasing, invoice generation, service revenue and reconciliation.
- [ ] More granular roles, staff self-service and appointment lifecycle automation.
- [ ] Operational intelligence and vertical expansion after validation.
