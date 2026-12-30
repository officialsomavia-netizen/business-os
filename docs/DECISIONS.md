# Architecture decision log

## DEC-0001 — Preserve V2 as a read-only reference
Status: accepted for Phase 0.
Decision: retain the exact uploaded V2 ZIP under `legacy/v2/`; do not evolve it into the public SaaS runtime.
Reason: it provides tested domain behavior, but its local SQLite/HTTP architecture has material production gaps.

## DEC-0002 — Backend owns business truth
Status: accepted.
Decision: all prices, durations, staff eligibility, availability, capacity and booking outcomes are resolved and validated by backend use cases. AI can request typed operations but cannot write directly to the database.
Reason: correctness, auditability and prevention of hallucinated commitments.

## DEC-0003 — Protein spacing is a salon-wide invariant
Status: accepted; fixed business rule.
Decision: protein appointment start times must be at least six hours apart across the tenant, regardless of staff; start-to-start; exclude cancelled appointments; enforce transactionally on create and reschedule.
Reason: confirmed operating constraint for the pilot.

## DEC-0004 — Do not lock the stack before verification
Status: pending.
Decision: compare suitable managed PostgreSQL, hosting, queue and messaging options against current free tiers, data portability, backups, sleep/pause behavior, regional latency, security and expected cost before selecting.
Reason: free-tier limits and provider terms change; architecture should not be chosen from stale assumptions.
