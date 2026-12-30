# Phase 2 — operations workspace and platform services

## Implemented in the development branch
- [x] Next.js / TypeScript RTL application and Supabase SSR auth/session refresh.
- [x] Signup, email confirmation callback, first-tenant onboarding and default editable weekly hours.
- [x] Tenant-aware dashboard and customer/service/staff screens.
- [x] Customer, service and staff APIs with server validation.
- [x] Calendar with database-backed available slots; booking create/reschedule/cancel APIs use trusted RPCs.
- [x] Business-hours editor and tenant-scoped team invitation links bound to invited email.
- [x] Inbox, conversation timeline, human takeover and staff reply outbox.
- [x] Inventory products, immutable stock movements, catalog-priced sales and expense ledger.
- [x] Durable reminder/outbound/AI job tables, worker claim leases, retries and dead-letter states.
- [x] AI receptionist tool orchestration with database-only availability and conversation-bound booking.
- [x] Signed WhatsApp webhook ingestion, provider message deduplication and delivery-status updates.
- [x] WhatsApp outbound/reminder workers and AI retry worker.
- [x] Unit tests, PostgreSQL integration tests and Deno Edge Function type checks configured in CI.

## External deployment gates still open
- [ ] Provision a Supabase project and apply migrations in a clean remote environment.
- [ ] Configure Supabase Auth redirect URLs, email delivery, service-role secrets and function secrets.
- [ ] Deploy Edge Functions and schedule outbound, reminder and AI retry workers.
- [ ] Configure Meta app, webhook verification, phone number ID, access token and supported Graph API version.
- [ ] Configure an AI provider key/model and test tool calling, safety, cost and latency.
- [ ] Add end-to-end live WhatsApp tests and delivery reconciliation for at-least-once sends.
- [ ] Complete independent security review, role/permission matrix, backup/restore drill, monitoring and incident playbook.
- [ ] Pilot with synthetic data first; only then consider real customer data.

No production credentials or customer records are stored in this repository.
