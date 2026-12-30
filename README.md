# Business OS

Multi-tenant Business Operations SaaS. Salon Nahila is the first pilot; the product is designed for multiple service-business verticals, not as a salon-only chatbot.

## Current codebase
- Legacy V2 is preserved unchanged under `legacy/v2/`.
- PostgreSQL/Supabase foundation with tenant isolation, RLS, booking RPCs, salon-wide protein spacing, business hours, capacity, staff eligibility and audit trail.
- Next.js / TypeScript RTL application with Supabase SSR authentication, signup, tenant onboarding, dashboard, calendar and authoritative slot picker.
- Customer, service, staff, business-hours and invitation management.
- Authenticated booking, customer, service, staff, inventory, sales and expense APIs.
- Inbox, human takeover, staff message outbox and AI-only response guards.
- Durable reminder/outbound/AI retry queues with claim, lease, backoff and dead-letter behavior.
- Supabase Edge Functions for AI receptionist orchestration, WhatsApp webhook ingestion, outbound WhatsApp messages, reminders and AI retries.

## Local development
1. Node.js 20+, Docker and Supabase CLI.
2. Copy `.env.example` to `.env.local` and configure Supabase URL and anon key.
3. Run `npm install`.
4. Run `supabase start` and `supabase db reset`.
5. Run `npm run dev`.

## Checks
- `npm run typecheck`
- `npm test`
- `npm run lint`
- `npm run build`
- GitHub Actions also runs PostgreSQL integration/concurrency tests, legacy V2 regression tests and Deno Edge Function type checks.

## Production boundary
This repository is not yet a deployed production service. A real Supabase project, secrets, scheduled worker invocations, Meta app verification, WhatsApp phone-number connection, AI provider key/model, backup/restore drill, monitoring, privacy review and end-to-end live-channel tests must be configured before onboarding real customers. WhatsApp delivery is at-least-once; reconciliation is required for possible duplicate sends after worker crashes.
