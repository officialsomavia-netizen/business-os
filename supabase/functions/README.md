# Supabase Edge Functions

## Functions

- `verify-whatsapp-connection`: authenticated owner/manager verification of a configured WhatsApp phone-number ID and access-token secret before the channel can be activated.
- `whatsapp-webhook`: public Meta webhook endpoint. GET verifies the subscription token; POST verifies `X-Hub-Signature-256`, ingests inbound messages idempotently, records delivery status updates and invokes the AI receptionist.
- `ai-receptionist`: internal tool-calling orchestration. It reads tenant data, checks database availability, can create only fixed-price conversation bookings, escalates uncertain/variable pricing and queues its response.
- `outbound-worker`: claims durable outbound message jobs and sends WhatsApp text messages.
- `reminder-worker`: claims due appointment reminders, rechecks appointment status and sends WhatsApp reminders.
- `ai-retry-worker`: claims failed/stale AI runs with bounded exponential backoff.

## Required Supabase function secrets

Set secrets in the Supabase project (never commit them):

- `SUPABASE_URL`
- `SUPABASE_SERVICE_ROLE_KEY`
- `SUPABASE_ANON_KEY` (used by authenticated WhatsApp connection verification)
- `INTERNAL_WORKER_SECRET` — long random secret shared only by internal workers.
- `META_APP_SECRET`
- `WHATSAPP_VERIFY_TOKEN`
- `META_GRAPH_API_VERSION` — explicitly choose a currently supported Graph API version for the Meta app.
- `WHATSAPP_TEMPLATE_LANGUAGE` — language code for approved templates.
- `WHATSAPP_OUTBOUND_TEMPLATE_NAME` — approved one-body-parameter template used for outbound messages outside WhatsApp's 24-hour service window.
- `WHATSAPP_REMINDER_TEMPLATE_NAME` — approved four-body-parameter appointment reminder template.
- One Meta WhatsApp access-token secret per connected phone number. Set `channel_connections.credential_secret_name` to that secret's exact environment-variable name. The owner settings screen verifies the secret against Meta before marking the connection active.
- `AI_API_KEY`
- `AI_MODEL`
- Optional `AI_API_BASE_URL` for an OpenAI-compatible chat-completions provider.

## Deployment and operations

Deploy each function with the Supabase CLI after setting the secrets. The webhook callback URL is the deployed `whatsapp-webhook` function URL; configure the same verify token in Meta and subscribe to the WhatsApp messages webhook field. The webhook function has JWT verification disabled because it validates Meta's HMAC signature itself.

Invoke `outbound-worker`, `reminder-worker`, and `ai-retry-worker` on a short recurring schedule (typically every minute) using Supabase scheduled functions or a trusted external scheduler. Send `x-internal-worker-secret` with each internal request. Do not expose that secret in browser code.

## Delivery guarantees and limitations

- Inbound WhatsApp messages are deduplicated by provider message ID.
- AI run creation and outbound/reminder jobs are durable and retryable.
- WhatsApp sends are at-least-once. A worker crash after Meta accepts a message but before the database records success can cause a duplicate send; reconcile delivery statuses from Meta webhooks.
- The current outbound adapter supports WhatsApp text and approved templates. Media, Instagram, billing and full OAuth onboarding are not implemented.
- No provider secrets or live Supabase project are configured in this repository. A deployment and end-to-end Meta test are still required before live customer use.
