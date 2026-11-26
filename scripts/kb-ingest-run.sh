#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

TARGET="local"
for arg in "$@"; do
  case "$arg" in
    --neon) TARGET="neon" ;;
    *) echo "ERROR: unknown argument '$arg' (use --neon for Render/Neon)" >&2; exit 1 ;;
  esac
done

[[ -f .env ]] && { set -a; . ./.env; set +a; }
: "${HELPFLOW_ADMIN_TOKEN:?HELPFLOW_ADMIN_TOKEN missing in .env}"

mkdir -p .tmp

echo "==> Validating knowledge base"
python3 scripts/kb-validate.py >/dev/null

if [[ "$TARGET" == "neon" ]]; then
  : "${PUBLIC_BASE_URL:?PUBLIC_BASE_URL missing in .env}"
  BASE_NO_SLASH="${PUBLIC_BASE_URL%/}"
  INGEST_URL="${BASE_NO_SLASH}/webhook/helpflow/kb-ingest"

  echo "==> Staging articles into Neon PostgreSQL"
  python3 scripts/kb-stage.py --neon
else
  N8N_PORT="${N8N_PORT:-5678}"
  INGEST_URL="http://127.0.0.1:${N8N_PORT}/webhook/helpflow/kb-ingest"

  echo "==> Staging articles into local PostgreSQL"
  python3 scripts/kb-stage.py
fi

echo "==> Triggering WF-00 at ${INGEST_URL}"
HTTP_CODE="$(curl -sS -o .tmp/kb-ingest-response.json -w '%{http_code}' \
  -X POST "$INGEST_URL" \
  -H "x-helpflow-admin-token: ${HELPFLOW_ADMIN_TOKEN}" \
  -H "Content-Type: application/json" \
  -d '{}')"

echo "HTTP $HTTP_CODE"
cat .tmp/kb-ingest-response.json
echo

if [[ "$HTTP_CODE" != "200" ]]; then
  echo "ERROR: ingestion webhook returned HTTP $HTTP_CODE" >&2
  if [[ "$TARGET" == "local" ]]; then
    docker compose logs --tail=80 n8n >&2 || true
  fi
  exit 1
fi

python3 - <<'PY'
import json, sys
from pathlib import Path

data = json.loads(Path(".tmp/kb-ingest-response.json").read_text(encoding="utf-8"))
required = [
    "run_id",
    "status",
    "documents_staged",
    "documents_pending",
    "documents_active",
    "documents_indexed",
    "chunks_total",
]
missing = [k for k in required if k not in data]
if missing:
    print(f"ERROR: response missing keys: {missing}", file=sys.stderr)
    sys.exit(1)
if data["status"] != "succeeded":
    print(f"ERROR: run status is {data['status']}", file=sys.stderr)
    sys.exit(1)

print(
    f"OK: run {data['run_id']} indexed={data['documents_indexed']} "
    f"chunks={data['chunks_total']} pending={data['documents_pending']}"
)
PY