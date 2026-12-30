# Product and engineering roadmap
The product remains a multi-tenant Business OS, not a salon-specific bot.

## Phase 0 — baseline and safety
- [x] Preserve V2, document architecture and add legacy regression CI.

## Phase 1 — SaaS database foundation
- [x] Tenant-aware PostgreSQL schema, RLS, transactional booking rules and concurrency test.
- [x] Append-only booking audit events and last-owner protection.

## Phase 2 — operations workspace (in progress)
- [x] Next.js / TypeScript RTL workspace scaffold and Supabase SSR authentication.
- [x] Tenant-aware dashboard reads.
- [x] Authenticated appointment list/create/reschedule/cancel API.
- [x] Read-only first-pass customers/services/appointments screens.
- [ ] Tenant onboarding, invitations, role matrix, and editable customer/service/staff management.
- [ ] Interactive calendar, appointment status workflow and owner override.
- [ ] Browser E2E, accessibility and mobile acceptance suite.

## Phase 3 — conversations and receptionist
- [ ] Inbox, message timeline, assignment and human takeover.
- [ ] Mock AI receptionist with typed tools and deterministic backend validation.
- [ ] Durable reminder queue, retries, idempotency and delivery audit.

## Phase 4 — Salon Nahila pilot
- [ ] Synthetic-data acceptance tests, recovery drill and pilot operating procedure.
- [ ] Real pilot only after security/privacy/backup gates.

## Phase 5 — live channels and AI providers
- [ ] WhatsApp Business Platform, webhook verification and consent/opt-out.
- [ ] Model adapter, cost controls, usage metering and human fallback.

## Phase 6 — commercial SaaS
- [ ] Self-serve onboarding, billing, entitlements, monitoring, incident response and portability.

## Phase 7 — inventory and finance
- [ ] Inventory, suppliers, stock movements, sales, expenses, invoices and reconciliation.
- [ ] Operational analytics and expand to adjacent service verticals only after validation.
