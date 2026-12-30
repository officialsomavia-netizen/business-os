# Business OS

Multi-tenant Business Operations SaaS. The first pilot is a hair salon; the product is not salon-specific.

## Current implementation
- Legacy V2 preserved unchanged under `legacy/v2/`.
- PostgreSQL/Supabase schema, tenant RLS and transactional booking RPCs under `supabase/`.
- Phase 2 application foundation: Next.js App Router, TypeScript, RTL workspace, Supabase SSR authentication, dashboard and booking API routes.
- Booking create/reschedule/cancel routes call database RPCs; browser-provided price and end time are never trusted.
- Health endpoint: `GET /api/health`.

## Local setup
1. Install Node.js 20+ and Docker.
2. Copy `.env.example` to `.env.local` and configure Supabase URL and anon key.
3. Run `npm install`.
4. Run `supabase start` and `supabase db reset`.
5. Run `npm run dev`.

## Checks
`npm run lint`, `npm run typecheck`, `npm test`, and `npm run build`.

No production secrets belong in git. Do not deploy publicly or import real customer data until authorization, recovery, backup/restore, privacy and operational gates are complete.