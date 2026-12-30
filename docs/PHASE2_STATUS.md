# Phase 2 — Operations workspace foundation

## Implemented
- Next.js 15 / React 19 / TypeScript application shell.
- Supabase SSR client and session refresh middleware.
- RTL-first responsive design tokens and login screen.
- Tenant-aware dashboard data reads protected by Supabase Auth + RLS.
- Appointment list API, booking create API backed by `create_booking`, reschedule and cancel APIs backed by their database RPCs.
- Strict booking input schema rejects client-controlled end time and arbitrary price fields.
- Health endpoint and unit tests for request validation/date-range boundaries.

## Not yet complete
- Tenant onboarding and invitation lifecycle.
- Full owner/manager/staff authorization matrix at application and database levels.
- Customer/service/staff management screens and APIs.
- Calendar interactions, status lifecycle, owner overrides.
- Inbox, AI receptionist, reminders and external messaging.
- Inventory, sales, expenses, invoices and finance reports.
- E2E browser testing, accessibility, deployment, monitoring and backup/restore drill.

## Safety
This is a development foundation. Supabase project credentials, live channels and customer data are not configured. Production readiness is not claimed.