#!/usr/bin/env bash
set -euo pipefail

: "${PGPASSWORD:?PGPASSWORD must be set by CI}"
PSQL=(psql -h localhost -U postgres -d business_os_test -v ON_ERROR_STOP=1)

# Use a clean Sunday fixture date not touched by the SQL boundary tests.
# Session A acquires the tenant advisory lock and holds its transaction briefly.
"${PSQL[@]}" -c "
  set role authenticated;
  set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
  begin;
  select public.create_booking(
    '10000000-0000-0000-0000-000000000001',
    '40000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000001',
    '30000000-0000-0000-0000-000000000001',
    '2027-01-24 12:00:00+00', 180, 1200
  );
  select pg_sleep(2);
  commit;
" >/tmp/booking-session-a.log 2>&1 &
session_a=$!

sleep 0.3

# Session B races for the same salon-wide protein start; it must wait, then reject.
set +e
"${PSQL[@]}" -c "
  set role authenticated;
  set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
  select public.create_booking(
    '10000000-0000-0000-0000-000000000001',
    '40000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000001',
    '30000000-0000-0000-0000-000000000002',
    '2027-01-24 12:00:00+00', 180, 1200
  );
" >/tmp/booking-session-b.log 2>&1
session_b_status=$?
set -e

wait "$session_a"

if [[ "$session_b_status" -eq 0 ]]; then
  echo "Concurrent duplicate protein booking was accepted."
  cat /tmp/booking-session-b.log
  exit 1
fi

if ! grep -q "PROTEIN_START_GAP_VIOLATION" /tmp/booking-session-b.log; then
  echo "Concurrent request failed for an unexpected reason:"
  cat /tmp/booking-session-b.log
  exit 1
fi

echo "Concurrent protein booking guard passed."
