#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if [[ ! -f .env ]]; then
  echo "ERROR: .env not found." >&2
  exit 1
fi

set -a; . ./.env; set +a

: "${PUBLIC_BASE_URL:?PUBLIC_BASE_URL missing in .env}"
: "${HELPFLOW_ADMIN_TOKEN:?HELPFLOW_ADMIN_TOKEN missing in .env}"
: "${NEON_DATABASE_URL_DIRECT:?NEON_DATABASE_URL_DIRECT missing in .env}"

BASE="${PUBLIC_BASE_URL%/}"
CHAT_URL="${BASE}/webhook/a1b2c3d4-e5f6-4789-9abc-def012345678/chat"
HEALTH_URL="${BASE}/webhook/helpflow/health"
TMP_DIR="$ROOT/.tmp"

mkdir -p "$TMP_DIR"

psql_neon() {
  if command -v psql >/dev/null 2>&1; then
    psql "$NEON_DATABASE_URL_DIRECT" -v ON_ERROR_STOP=1 -Atc "$1"
  else
    docker compose exec -T postgres psql "$NEON_DATABASE_URL_DIRECT" -v ON_ERROR_STOP=1 -Atc "$1"
  fi
}

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

echo "==> 1. HTTPS reachability"
CODE="$(curl -sS -o /dev/null -w '%{http_code}' --max-time 60 "${BASE}/healthz" || echo '000')"
echo "    GET ${BASE}/healthz -> HTTP $CODE"
[[ "$CODE" == "200" ]] || fail "public /healthz returned HTTP $CODE"

echo "==> 2. Protected health webhook"
CODE="$(curl -sS -o "$TMP_DIR/s11-health.json" -w '%{http_code}' --max-time 60 \
  -H "x-helpflow-admin-token: ${HELPFLOW_ADMIN_TOKEN}" "$HEALTH_URL" || echo '000')"
echo "    GET ${HEALTH_URL} -> HTTP $CODE"
[[ "$CODE" == "200" ]] || fail "protected health returned HTTP $CODE"

python3 - "$TMP_DIR/s11-health.json" <<'PY'
import json, sys
from pathlib import Path

d = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
assert d.get("status") == "ok", d
assert d.get("checks", {}).get("db") == "ok", d
assert d.get("checks", {}).get("pgvector") == "ok", d
assert (d.get("checks", {}).get("kb_chunks") or 0) > 0, d
print(f"    status=ok db=ok pgvector=ok kb_chunks={d['checks']['kb_chunks']}")
PY

echo "==> 3. Chat round-trip"
SESSION="verify-$(date +%s)-$RANDOM"
BODY="$(python3 -c 'import json,sys; print(json.dumps({"action":"sendMessage","chatInput":"How do I invite another user to my workspace?","sessionId":sys.argv[1],"messageId":"m-1"}))' "$SESSION")"
CODE="$(curl -sS -o "$TMP_DIR/s11-chat.json" -w '%{http_code}' --max-time 120 -X POST "$CHAT_URL" \
  -H "Content-Type: application/json" -d "$BODY" || echo '000')"
echo "    POST chat -> HTTP $CODE"
[[ "$CODE" == "200" ]] || fail "chat webhook returned HTTP $CODE"

TICKET_REF="$(python3 - "$TMP_DIR/s11-chat.json" <<'PY'
import json, sys
from pathlib import Path

d = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
assert d.get("route") in ("auto_answer", "human_review"), d
assert d.get("ticket_ref"), d
ids = [s.get("document_id") if isinstance(s, dict) else s for s in d.get("sources", [])]
print(f"    route={d['route']} sources={ids} ticket_ref={d['ticket_ref']}", file=sys.stderr)
print(d["ticket_ref"])
PY
)"

echo "==> 4. Neon persistence check"
TICKETS="$(psql_neon "SELECT count(*) FROM helpflow.tickets;")"
CHUNKS="$(psql_neon "SELECT count(*) FROM public.helpflow_kb_chunks;")"
ACTIVE_DOCS="$(psql_neon "SELECT count(*) FROM helpflow.kb_documents WHERE status = 'active' AND last_indexed_at IS NOT NULL;")"
echo "    tickets=$TICKETS chunks=$CHUNKS indexed_docs=$ACTIVE_DOCS"

[[ "$TICKETS" -ge 1 ]] || fail "Neon has no tickets"
[[ "$CHUNKS" -gt 0 ]] || fail "Neon has no KB chunks"
[[ "$ACTIVE_DOCS" -gt 0 ]] || fail "Neon has no indexed KB documents"

# Clean up the synthetic test ticket so it doesn't clutter the database.
psql_neon "DELETE FROM helpflow.tickets WHERE public_ref = '${TICKET_REF}';" >/dev/null || true

echo "PASS: Render deployment and Neon persistence verified."