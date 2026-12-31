# Business OS — Master Product & Engineering Roadmap

**Product thesis:** One operating system for independent businesses. Start with salons, prove a repeatable product, then expand through vertical modules—not separate one-off apps.

This is the canonical roadmap. Implementation phases are ordered by dependency and risk, not by reducing the product vision. Changes to scope or order require evidence from an audit, test result, production constraint, or customer validation.

## 1. Product architecture and boundaries

### Shared SaaS core
- Identity, tenant membership, roles and permission policies.
- Tenant provisioning, settings, localization and business profile.
- Customers/contacts and consented interaction history.
- Workflow engine for appointments, tasks, status transitions and business rules.
- Notifications, durable jobs, retries, idempotency and delivery tracking.
- Reporting, audit trail, exports and data lifecycle controls.
- Integrations behind provider-independent adapters.
- Subscription plans, entitlements, usage metering and platform administration.

### Vertical modules
- **Salon OS (first vertical):** services, staff, skills, opening hours, capacity, appointment rules, customer visits, salon-specific reporting.
- Future verticals are not committed until Salon OS is validated. Each must reuse the shared core and add only its own domain model, workflows and acceptance tests.

### Non-negotiable engineering rules
1. Tenant isolation is enforced in the database and server/API, then tested with hostile cross-tenant cases.
2. The browser is never authoritative for permissions, prices, durations, availability, financial totals or workflow transitions.
3. Critical state changes are transactional, permission-checked and audited.
4. No destructive migration or replacement of the currently used pilot app without verified export, restore and rollback.
5. A feature is not complete because it exists in code. It is complete only after relevant automated tests and end-to-end acceptance checks pass.
6. Secrets never enter source control or client bundles. Public browser keys may be public by design; privileged keys must remain server-side.
7. AI may interpret and propose actions; deterministic application services validate and execute them.

## 2. Current baseline — evidence-based

Statuses below distinguish repository artifacts from a deployed, integrated and verified product.

| Area | Current evidence | Status |
|---|---|---|
| Existing pilot experience | `docs/app.html` is the current GitHub Pages app used by the project owner | Present; runtime and security re-audit required |
| Existing pilot persistence | Browser app uses Supabase-backed account data | Present; tenant isolation and recovery must be independently verified |
| SaaS database foundation | PostgreSQL/Supabase migrations, tenant-aware keys and RLS are in repository | Implemented in repository; deployment/integration with pilot not established |
| Trusted booking operations | Create/reschedule/cancel RPCs and documented validation rules | Implemented in repository; end-to-end integration not established |
| Appointment completion | Dedicated completion RPC and audit behavior documented in foundation | Repository implementation; live pilot parity not established |
| Structured web client | `web/` contains a separate application implementation | Separate workstream; not assumed to be the live pilot |
| Salon setup management | Phase 6 work exists on an open pull request | Not accepted into the live product |
| Production readiness | API/UI integration, complete role matrix, independent-session concurrency, recovery drill, monitoring and production secrets remain gates | Not ready to certify |

**Baseline safety:** preserve the current pilot and its data. Treat `docs/app.html` as the current user-facing reference until a replacement has passed parity and migration gates. Do not tell users to switch to the separate `web/` app as a substitute.

## 3. Delivery phases and acceptance gates

### Phase 0 — baseline, inventory and safety
**Goal:** know exactly what exists and protect it.

Work:
- Inventory the live pilot, repository, migrations, CI, open pull requests and deployment configuration.
- Record current data model, business rules, authentication flow and known limitations.
- Establish repeatable backups/exports before data-affecting work.
- Identify the canonical production path and remove ambiguity between pilot and development clients.
- Add a test matrix and track every finding with severity, evidence and owner.

Acceptance:
- Current app and data have a documented preservation/restore path.
- Every major feature is classified as verified, partially verified, missing or blocked.
- No undocumented destructive change is made.

### Phase 1 — secure multi-tenant SaaS core
**Goal:** make tenant and identity boundaries trustworthy.

Work:
- Complete tenant-aware schema, migrations, foreign keys, uniqueness and indexes.
- Verify RLS and server authorization for every tenant-owned read/write path.
- Complete membership lifecycle, owner/manager/staff roles, invitations, suspension and recovery.
- Establish secure sessions, rate limiting, security headers, CSRF/CORS policy and secret management.
- Add append-only audit events for sensitive operations.
- Build tenant export, retention and deletion workflows.

Acceptance:
- Automated cross-tenant read/write/IDOR tests pass for every resource.
- Role matrix tests cover allowed and denied actions.
- No direct client write bypasses trusted business operations.
- Migration, rollback and export tests pass.
- No critical/high security finding remains open.

### Phase 2 — Salon OS operational engine
**Goal:** complete reliable salon workflows end-to-end.

Work:
- Services, pricing, duration, staff, skills, working hours and capacity.
- Appointment create, reschedule, cancel, confirm, complete and no-show lifecycle.
- Customer records and visit history.
- Owner and staff workspaces with explicit permission boundaries.
- Calendar/day/week views and operational dashboard.
- Server-side validation for all salon rules.

Preserved domain rules:
- Protein appointments last 120–240 minutes.
- Protein starts are at least six hours apart across the tenant, regardless of employee.
- The six-hour rule is start-to-start; cancelled bookings do not block.
- Ordinary services are not subject to the protein gap.
- Capacity and same-staff overlap rules are enforced transactionally.
- Price, duration, eligibility, hours and availability are derived/validated by the backend.
- Any override requires permission, a reason and immutable audit evidence.

Acceptance:
- Owner and staff can complete their permitted workflows on real devices.
- Concurrent independent sessions cannot bypass booking constraints.
- Timezone, daylight-saving and opening-boundary tests pass.
- All state transitions are audited and unauthorized transitions are rejected.

### Phase 3 — responsive product experience
**Goal:** a polished, accessible daily-use product.

Work:
- Mobile-first responsive experience, RTL and Arabic/Darija/French support.
- Consistent navigation, forms, loading/empty/error states and validation.
- Accessibility, keyboard behavior and readable contrast.
- Reliable session expiry, offline/network failure handling and conflict messaging.

Acceptance:
- Core owner/staff workflows pass mobile and desktop browser checks.
- No critical navigation, layout, localization or data-loss defects.
- Error states explain recovery without exposing secrets or internal details.

### Phase 4 — self-service business onboarding
**Goal:** a business owner can activate a tenant without developer intervention.

Work:
- Signup, business creation, owner bootstrap and onboarding checklist.
- Guided setup for services, team, hours, capacity, rules and branding.
- Import/export templates and validation.
- Demo/sandbox mode clearly separated from real customer data.

Acceptance:
- A new test business can sign up, configure and perform its first valid workflow without manual database edits.
- Tenant setup is isolated and repeatable.
- Invalid/incomplete setup is safely blocked with actionable guidance.

### Phase 5 — Salon Nahila controlled pilot
**Goal:** validate the complete salon product in real operating conditions.

Work:
- Configure Nahila only after core security and recovery gates pass.
- Run synthetic-data acceptance tests before limited real use.
- Train owner/staff and document support/incident procedures.
- Measure booking completion, cancellations, no-shows, staff workload, response time and owner time saved.

Acceptance:
- Written pilot acceptance, documented issues and resolution ownership.
- Backup restore has been demonstrated, not merely configured.
- Privacy, access, incident and support procedures are operational.
- Pilot can be paused and data exported without lock-in.

### Phase 6 — messaging, automation and AI receptionist
**Goal:** reduce repetitive work without compromising correctness.

Work:
- Conversation inbox, timeline, assignment and human takeover.
- Reminder jobs with retry, deduplication, delivery status and audit.
- WhatsApp Business Platform and other channels through adapters.
- AI intent classification and narrow typed tool interface.
- Explicit consent, opt-out, retention and cost controls.

Acceptance:
- AI never invents price, policy or availability.
- Booking actions require server confirmation.
- Human takeover reliably stops automation.
- Duplicate/replayed provider events do not duplicate actions.
- Provider failure falls back safely and is observable.

### Phase 7 — finance, inventory and business intelligence
**Goal:** expand the operating system beyond scheduling.

Work:
- Sales, expenses, invoices/receipts and cash reconciliation.
- Inventory, stock movements, suppliers and purchasing.
- Reliable revenue, margin, utilization and retention reports.
- Exports and audit-ready financial records.

Acceptance:
- Totals reconcile against source transactions.
- Permission and tenant tests cover all financial/inventory resources.
- Reports are reproducible and clearly define their date/time and calculation rules.

### Phase 8 — commercial SaaS operations
**Goal:** operate and sell the platform sustainably.

Work:
- Plans, billing, entitlements, trials, renewals, failed-payment handling and cancellation.
- Platform admin/support tools with least privilege and audited access.
- Monitoring, alerting, logs, incident response and status communications.
- Automated backups and scheduled restore drills.
- Terms, privacy, data processing, portability and deletion workflows.
- Usage/cost metering and support operations.

Acceptance:
- Subscription state reliably gates entitlements.
- Billing events are idempotent and auditable.
- Restore drills meet documented recovery objectives.
- Support/admin access is permissioned and audited.
- Operational runbooks and incident response are tested.

### Phase 9 — additional business verticals
**Goal:** expand only after the salon product is repeatable.

Work:
- Validate one new vertical through customer discovery and workflow mapping.
- Identify reusable core versus genuinely vertical-specific capabilities.
- Add a vertical module and configuration, not a forked product.
- Repeat security, workflow, UX and commercial acceptance gates.

Acceptance:
- New vertical passes its own domain invariants and end-to-end tests.
- Existing Salon OS behavior remains regression-free.
- Shared core changes do not weaken tenant isolation or existing customers.

## 4. Continuous quality system

Every delivery follows this loop:

**Audit → Reproduce → Prioritize → Implement → Test → Review diff → Deploy safely → Verify → Update roadmap.**

Severity:
- **P0:** data exposure/loss, cross-tenant access, payment/security incident. Stop release and contain.
- **P1:** core workflow broken, incorrect booking/financial state, privilege escalation. Fix before release.
- **P2:** important usability or reliability defect with a safe workaround.
- **P3:** polish, enhancement or non-blocking optimization.

Required test layers:
- Unit tests for domain rules and calculations.
- Database integration tests for constraints, RLS and transactions.
- Independent-session concurrency tests for critical writes.
- API authorization and negative tests.
- End-to-end owner/staff workflows.
- Mobile/RTL/localization regression checks.
- Backup/restore and migration/rollback drills.
- Dependency, secret and static security checks.

A passing build is necessary but not sufficient. A green CI pipeline does not prove production integration, deployment, tenant isolation or recovery.

## 5. Immediate execution order

1. Re-audit the current `docs/app.html` pilot and map each user-visible feature to its data path and security boundary.
2. Inspect all Supabase migrations and CI results; run or repair disposable-database tests, including independent-session concurrency coverage.
3. Identify the exact gap between the current pilot and the secure SaaS foundation.
4. Choose a non-destructive integration/migration path with export, backup and rollback evidence.
5. Complete the salon owner/staff role matrix and operational workflows.
6. Only then proceed to onboarding, pilot expansion, messaging/AI, billing and additional verticals.

## 6. Decision log and change control

- The product remains a sellable multi-business SaaS; it is not limited to one salon.
- Salon is the first vertical and validation market.
- The current `docs/app.html` pilot and its data must be preserved while the production architecture is completed.
- The PostgreSQL/Supabase foundation is not considered integrated into the live pilot until the integration is demonstrated and tested.
- The separate `web/` client is not the live pilot by assumption.
- Open pull requests are not product capabilities until reviewed, tested, merged and integrated into the canonical app.
- Phase completion is based on acceptance evidence, not calendar dates or code presence.

**North-star outcome:** a business owner can subscribe, configure their business, invite staff, operate daily workflows securely, understand performance, get support, and leave with their data—without developer intervention.


## 7. Verified progress — 2026-12-31

- Disposable PostgreSQL 16 integration suite passed on commit `331e214b`, including tenant isolation, booking invariants, staff create/cancel/reschedule/complete boundaries, and independent-session protein booking serialization.
- Customer deletion is now restricted to owners/managers in migration `20261231000400_customer_permissions.sql`; a staff-denial test was added and passed in the PostgreSQL run on commit `6a43e33d`.
- The pilot save handler in `docs/app.html` no longer reloads server data automatically after a failed optimistic update; it preserves the pending in-memory snapshot instead. This is a loss-prevention improvement, not a complete conflict-resolution workflow.
- Documentation and the latest CI run are being rechecked after the customer-permission test and README update.

**Important unverified boundary:** repository search found no migration defining the live pilot's `app_data` table or its RLS policies. The live Supabase policy, deployed migration state, and real-browser save/conflict behavior therefore remain unverified. Do not infer production isolation from the separate relational foundation tests.

**Next required execution:** establish the live `app_data` schema/RLS and deployed migration state through authorized database access; complete a safe save-conflict recovery path; then map each live pilot workflow to the relational API without switching the current user to the separate `web/` client.
