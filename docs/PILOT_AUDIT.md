# Current pilot application — static audit

**Target:** `docs/app.html` on `main`  
**Audited revision:** `e10c06cd885e064ebfd645fcf04a4b9fc6cc4c79`  
**Method:** source-level review of the complete HTML/JavaScript file. This is not a live-browser, database-policy, penetration or runtime test.

## Executive result

The file is a useful single-page salon pilot, but it is not yet a production SaaS application. Its main data model is one JSON document per authenticated user in `app_data`; appointment rules and all business workflows execute in the browser. This is a major gap between the current pilot and the repository's separate PostgreSQL tenant-aware foundation.

Do not replace this app or migrate its data until an export and restore path has been demonstrated.

## Findings

### P1 — Critical business rules are enforced only in the browser
**Evidence:** `check()` and `save()` implement staff skill, opening hours, capacity, overlap, protein duration and six-hour spacing in client JavaScript. The client updates `app_data.data` directly through Supabase.

**Risk:** browser code is modifiable and cannot be the final authority. A crafted client or direct permitted row update can bypass the appointment invariants. The separate SQL booking RPC foundation does not protect this pilot unless the app is migrated to and uses those RPCs.

**Required fix:** move the canonical appointment model and all validation/state transitions to trusted server/database operations. The UI must call validated operations; it must not write appointment state as an unrestricted JSON document.

### P1 — No real staff identity or permission boundary in the pilot
**Evidence:** the team UI stores staff names, service skill indexes, days off and active state inside the same user-owned JSON document. Authentication is a single Supabase user session; no staff membership/login or role checks are visible in this file.

**Risk:** owner/staff permissions, assigned-staff restrictions and accountability cannot be enforced as separate identities in this app.

**Required fix:** implement tenant memberships and explicit roles/permissions in the canonical backend, then connect staff profiles to authenticated identities. Test every allowed and denied action.

### P1 — Tenant isolation depends entirely on unverified `app_data` RLS
**Evidence:** `load()` reads `app_data` with `select('data,version').maybeSingle()` without an explicit `user_id` filter; updates and inserts use the current auth user's ID. The file does not define or prove the table's RLS policies.

**Risk:** the source file alone cannot establish that one account cannot read or modify another account's JSON row. A UI observation that a second account appears empty is not a security test.

**Required fix:** inspect the deployed `app_data` schema, grants and RLS policies; verify anonymous denial and cross-user read/insert/update/delete denial using independent authenticated sessions. Add database tests. Do not rely on UI behavior.

### P1 — Save conflict/failure can discard the user's latest edit
**Evidence:** `keep()` performs a version-conditional update. If the update errors or affects no rows, it calls `load()`, which replaces in-memory `db` with the server copy, then displays a message asking the user to retry. The pending local change is not preserved for retry.

**Risk:** a network failure or concurrent edit can discard a change that the user believed they were saving.

**Required fix:** preserve a pending local snapshot and show a conflict-resolution/retry flow. Never silently replace unsaved local state. Add tests for network failure, stale version and simultaneous edits.

### P2 — Financial and inventory records are not a normalized ledger
**Evidence:** appointments, expenses, stock and sales are stored as arrays inside `db`; product sale decrements quantity and appends a sale record in the same JSON document. Revenue is calculated from completed appointments and sales records.

**Risk:** there is no independently constrained transaction ledger, immutable stock movement history, invoice model or reconciliation trail. Corrections and auditability are limited.

**Required fix:** model sales, expenses, stock movements and appointment charges as tenant-scoped relational records with transactional writes and audit events. Preserve historical prices and reconcile report definitions.

### P2 — Booking time calculations are based on browser-local date/time strings
**Evidence:** `at()` parses `a.day+'T'+a.h+'Z'`, treating the entered wall-clock time as UTC for the six-hour comparison. The app does not use a stored tenant timezone in this path.

**Risk:** timezone interpretation is implicit and can produce incorrect comparisons when browser timezone and business timezone differ; DST and cross-midnight behavior are not formally tested.

**Required fix:** store canonical timestamps and tenant timezone in the backend; validate salon-local business hours and DST boundaries server-side.

### P2 — Customer and business data lifecycle controls are absent from this client
**Evidence:** no export, deletion, retention, consent or account recovery workflow is implemented in this file.

**Risk:** the pilot cannot yet demonstrate the data portability and privacy lifecycle expected of a commercial SaaS.

**Required fix:** implement and test tenant export, retention/deletion policy, consent handling where applicable, and account recovery through the canonical backend.

## Strengths to preserve

- Existing pilot has a compact, usable Arabic RTL mobile interface and a dark/light theme.
- Authentication is delegated to Supabase Auth rather than implementing password storage in the browser.
- The version condition on updates is a useful first attempt to detect concurrent edits; retain the protection but fix the data-loss behavior.
- The app has practical salon workflows for appointments, customers, services, staff profiles, inventory, expenses and settings.
- Existing data and familiar workflows are valuable pilot assets and must be preserved during migration.

## Required next verification tasks

1. Inspect the deployed `app_data` table definition, RLS policies, grants and indexes; record the exact deployed schema revision.
2. Run independent-session cross-account tests for read, insert, update and delete, including guessed row IDs.
3. Reproduce save failure and stale-version conflict; verify that the user's unsaved change is recoverable.
4. Run the current SQL migrations and integration tests against a disposable PostgreSQL 16 database; inspect CI results and add independent-session concurrency tests.
5. Produce a field-by-field mapping from the current JSON shape (`c/a/s/t/g/i/x/v`) to the normalized tenant schema before any migration.
6. Build a non-destructive export/import rehearsal with counts, validation, rollback and restore evidence.
7. Integrate the pilot UI only after the above backend contract is verified; keep the existing pilot usable until parity and migration gates pass.

## Release decision

**Not approved for commercial production or onboarding unrelated businesses yet.** The app may continue as a controlled pilot only with awareness that browser-side rules are not a security boundary. The most urgent blockers are server-authoritative operations, verified tenant isolation, staff permissions and recoverable persistence.
