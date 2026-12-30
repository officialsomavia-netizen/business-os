# Product and engineering roadmap

The roadmap preserves the full Business OS vision. Phases are implementation order, not a reduction in product scope.

## Phase 0 — baseline and safety
- Preserve legacy V2.
- Document architecture, invariants, risks and acceptance criteria.
- Add CI and decide target stack based on verified current limits, cost and portability.
- No public deployment or live customer data.

## Phase 1 — SaaS foundation
- Multi-tenant relational schema and migrations.
- Authentication, tenant membership, roles and permissions.
- Tenant isolation at query, API and database layers.
- Audit events, secure sessions, rate limits and security headers.
- Transactional booking engine with the six-hour protein rule and concurrency tests.
- Data export and tenant deletion/retention policy.

Acceptance: automated cross-tenant attack tests; concurrent booking tests; migration/rollback tests; no tenant can read or mutate another tenant's records.

## Phase 2 — salon operations workspace
- Owner and staff workspaces with permissions.
- Calendar/day/week views and appointment lifecycle.
- Customers, staff, skills, services, pricing and business settings.
- Dashboard with booking, cancellation, no-show, utilization and revenue metrics.
- Responsive RTL and Darija/Arabic/French localization.

Acceptance: complete end-to-end workflows for owner and staff; API authorization tests; mobile browser checks; backend remains source of truth.

## Phase 3 — conversations and receptionist
- Conversation inbox and message timeline.
- Human takeover and assignment.
- AI receptionist in mock mode using a narrow, typed tool interface.
- Quote/availability escalation rules and safe fallback.
- Durable reminders, retries, deduplication and delivery audit.

Acceptance: AI cannot invent price or availability; booking actions require backend confirmation; takeover stops automated replies; duplicate provider events do not duplicate actions.

## Phase 4 — Salon Nahila pilot
- Configure Nahila's team, services, hours and confirmed booking rules.
- Run staff/owner acceptance tests with synthetic data first.
- Pilot with limited real users only after security, privacy, backup and recovery checks.
- Measure booking completion, response time, no-show rate, staff workload and owner time saved.

Acceptance: pilot sign-off, incident process, verified backup restore and documented operating procedure.

## Phase 5 — live channels and AI providers
- WhatsApp Business Platform integration.
- Provider webhook verification, idempotency and delivery state.
- Model provider adapter, budget controls, usage metering and fallback.
- Consent, opt-out and retention controls.

Acceptance: verified webhook security; cost per conversation measured; human fallback works; no live send without explicit customer/business configuration.

## Phase 6 — commercial SaaS
- Self-serve onboarding and tenant setup.
- Subscription plans, billing, entitlements and usage limits.
- Monitoring, backups, restore drills, incident response and support tooling.
- Tenant export, portability and deletion workflows.

## Phase 7 — financial and inventory modules
- Inventory, stock movements, suppliers and purchase tracking.
- Sales, expenses, invoices and cash reconciliation.
- Reports, forecasts and administrative intelligence.
- Expand to adjacent service verticals only after salon workflows are stable.

## Long-term retention moat
- Business memory: policies, service catalog, operating patterns and decisions.
- Customer memory: consented preferences, visit history and communication timeline.
- Operational reliability: bookings, reminders, staff workload and auditability.
- Actionable intelligence: retention, no-shows, demand and revenue patterns.
- Integrations and portability: messaging, calendar, payments later, data export.
- Vertical workflows that encode real operating constraints, not a generic chatbot.
