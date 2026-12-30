# DEC-0004 — Initial platform choice for the pilot

Status: accepted for implementation as a reversible pilot decision (2026-12-30).

## Decision

Use **Supabase (PostgreSQL + Auth + Row Level Security + Edge Functions)** as the first hosted backend for the pilot, with a portable SQL/domain layer and a separately deployable web client. Do not make Supabase-specific client calls from the domain layer. Keep WhatsApp and AI providers behind adapters.

This is a staging/pilot choice, not a claim that the free tier is production-ready. Re-evaluate before inviting real customers or committing to paid production use.

## Why this is the best first step

- The product needs relational transactions, tenant isolation, authentication and authorization. Supabase provides managed PostgreSQL, Auth and database RLS in one integrated service.
- The free tier is useful for development and synthetic-data acceptance testing: current published limits include 500 MB database, 5 GB egress and 50,000 MAU. Free projects can pause after seven days of low activity and do not include automatic backups.
- The Pro tier currently starts at $25/month and includes daily backups retained for seven days; this is the minimum planning baseline before a real customer pilot that depends on availability and recoverability.
- Cloudflare Workers Free currently includes 100,000 requests/day but a 10 ms CPU limit per request. It may be useful for a static frontend/edge layer, but is not required for the first backend milestone.
- Neon Free is a credible PostgreSQL alternative (1 GB storage, 100 CU-hours/project/month and scale-to-zero after five minutes), but it does not provide the same integrated Auth + RLS + Edge Functions workflow. Reconsider if database portability, compute behavior or cost becomes a constraint.

## Guardrails

1. The application domain layer uses repository/service interfaces; no Supabase SDK types leak into core booking rules.
2. Use PostgreSQL migrations committed to Git. No dashboard-only schema changes.
3. Every tenant-owned table gets RLS enabled and forced where supported; policies derive tenant membership from the authenticated identity, never from a client-supplied tenant ID alone.
4. Browser clients use only the publishable/anon key. The service-role key is server-only and never shipped to a browser.
5. Booking writes run through server-side use cases / database transactions. AI never writes directly to tables.
6. Add cross-tenant read/write denial tests, privilege tests and concurrent booking tests before pilot.
7. Free tier is only for development and synthetic-data testing. Before real customer data: paid production plan or an independently verified backup/restore and uptime arrangement, HTTPS, monitoring, retention and incident procedures.
8. Keep exports and migrations in standard PostgreSQL formats to reduce lock-in.

## Re-evaluation triggers

- Need for durable queues/scheduled jobs beyond the selected plan.
- Need for stronger uptime/support guarantees or regional placement.
- Measured database compute/egress costs exceed an alternative.
- Supabase-specific behavior begins leaking into core domain logic.
- Security review finds the chosen Auth/RLS model insufficient.

## Source snapshot

- Supabase pricing: https://supabase.com/pricing
- Supabase free-plan backups: https://supabase.com/kb/faqs/platform/free-plan-backups
- Supabase free project pausing: https://supabase.com/docs/guides/platform/free-project-pausing
- Cloudflare Workers pricing: https://developers.cloudflare.com/workers/platform/pricing/
- Neon plans: https://neon.com/docs/introduction/plans

Published limits change; re-check before provisioning or launch.
