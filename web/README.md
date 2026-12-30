# Business OS — web MVP

Mobile-first Arabic RTL interface: email/password login, today's appointments, customer creation, booking, rescheduling, cancellation.

## Local setup
1. Create a Supabase project.
2. From the repository root, install the Supabase CLI and link the project:
   `supabase login`
   `supabase link --project-ref YOUR_PROJECT_REF`
3. Apply migrations:
   `supabase db push`
4. In Supabase Authentication, create the first owner account (email/password).
5. The current SQL foundation has no self-service invitation or owner onboarding screen yet. To bootstrap the first salon, run the trusted function as the authenticated owner from a signed-in SQL/API session; do not expose the service-role key in the browser. This step needs a secure one-time admin workflow before production use.
6. In `web/`, copy `.env.example` to `.env.local` and fill the Supabase Project URL and publishable/anon key (never the service-role key).
7. Run `npm install`, then `npm run dev`.

## Deploy
Build with `npm run build` and deploy the `web/dist` folder to Vercel or another static host. Set `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` as build environment variables. Add the deployed URL to Supabase Auth's Site URL and redirect allow-list.

## Current limitations
- This is an initial UI slice, not production-ready. No first-owner bootstrap/onboarding UI, password reset UI, invite flow, staff-specific role UI, notifications, calendar week view, or owner override.
- Reschedule currently changes time and staff only; it keeps service, duration and price. Database RPC currently doesn't support service changes.
- Reads are direct Supabase queries under RLS; booking mutations use the trusted database RPCs.
- Appointment day boundaries currently use the device timezone. Align device timezone with the salon until tenant-timezone date filtering is added.
- Browser-side confirmation is used for cancellation. A dedicated accessible confirmation dialog should replace native prompts before production.
- Do not use real customer data until actual Supabase Auth/RLS, role matrix, backups/restore and monitoring are reviewed and tested.
