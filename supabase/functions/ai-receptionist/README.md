# AI receptionist edge function

This is a provider-agnostic, tool-calling receptionist. It does not have direct database credentials beyond the Supabase service-role client and cannot write arbitrary SQL.

## Required function secrets

- `SUPABASE_URL`
- `SUPABASE_SERVICE_ROLE_KEY`
- `INTERNAL_WORKER_SECRET` — high-entropy secret sent in `x-internal-worker-secret`
- `AI_API_KEY`
- `AI_MODEL`
- Optional `AI_API_BASE_URL` (defaults to an OpenAI-compatible `/v1` endpoint)

Deploy with JWT verification disabled only because this function enforces its own internal worker secret. Never expose the worker secret or service-role key in browser code.

## Guardrails

- Skips conversations already assigned to a human or closed.
- Uses database service records and the authoritative availability RPC.
- Uses a conversation-bound booking RPC that rechecks human takeover, service price type and database booking constraints.
- Does not auto-book variable-price services; it escalates them to an owner.
- Human takeover blocks AI outbound messages at the database RPC boundary.
- Outbound AI messages are queued in the durable outbox with an idempotency key.
- Duplicate inbound messages are deduplicated through `ai_conversation_runs`.

## Not yet connected

The function is not automatically invoked by a live WhatsApp/Instagram webhook. A verified inbound-channel adapter and outbound worker must be deployed and configured before customers can use it. No AI provider key or live channel secret is committed to the repository.
