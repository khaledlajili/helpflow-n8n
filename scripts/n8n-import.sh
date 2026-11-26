#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if [[ ! -f .env ]]; then
  echo "ERROR: .env not found." >&2
  exit 1
fi

set -a; . ./.env; set +a

PG_USER="${POSTGRES_USER:-n8n}"
PG_DB="${POSTGRES_DB:-n8n}"
N8N_PORT="${N8N_PORT:-5678}"
BASE_URL="http://127.0.0.1:${N8N_PORT}"
TMP="$ROOT/.tmp"

MODE="all"
for arg in "$@"; do
  case "$arg" in
    --base-only) MODE="base" ;;
    --chat-only) MODE="chat" ;;
    *) echo "ERROR: unknown argument '$arg' (use --base-only or --chat-only)" >&2; exit 1 ;;
  esac
done

: "${POSTGRES_PASSWORD:?POSTGRES_PASSWORD missing in .env}"
: "${HELPFLOW_ADMIN_TOKEN:?HELPFLOW_ADMIN_TOKEN missing in .env}"
: "${CLOUDFLARE_ACCOUNT_ID:?CLOUDFLARE_ACCOUNT_ID missing in .env}"
: "${CLOUDFLARE_API_TOKEN:?CLOUDFLARE_API_TOKEN missing in .env}"

if [[ "$CLOUDFLARE_ACCOUNT_ID" == "replace-me" || "$CLOUDFLARE_API_TOKEN" == "replace-me" ]]; then
  echo "ERROR: CLOUDFLARE_ACCOUNT_ID or CLOUDFLARE_API_TOKEN is still a placeholder in .env" >&2
  exit 1
fi

if [[ "$MODE" != "base" ]]; then
  : "${GROQ_API_KEY:?GROQ_API_KEY missing in .env}"
  : "${OPENROUTER_API_KEY:?OPENROUTER_API_KEY missing in .env}"
  : "${HELPFLOW_REVIEWER_TOKEN:?HELPFLOW_REVIEWER_TOKEN missing in .env}"
  GROQ_MODEL="${GROQ_MODEL:-openai/gpt-oss-20b}"
  OPENROUTER_MODEL="${OPENROUTER_MODEL:-nvidia/nemotron-3-super-120b-a12b:free}"
fi

mkdir -p "$TMP"
cleanup() {
  rm -f "$TMP/helpflow-credentials.json" "$TMP/00-kb-ingest.json" "$TMP"/0[1-5]-*.json
  docker compose exec -T n8n sh -c 'rm -f /tmp/helpflow-credentials.json /tmp/00-kb-ingest.json /tmp/0[1-5]-*.json' >/dev/null 2>&1 || true
}
trap cleanup EXIT

psql_n8n() {
  docker compose exec -T postgres psql -v ON_ERROR_STOP=1 -U "$PG_USER" -d "$PG_DB" "$@"
}

wait_health() {
  for _ in $(seq 1 90); do
    if curl -fsS "${BASE_URL}/healthz" >/dev/null 2>&1; then
      return 0
    fi
    sleep 2
  done
  echo "ERROR: n8n did not become healthy at ${BASE_URL}/healthz" >&2
  docker compose logs --tail=80 n8n >&2
  return 1
}

resolve_workflow_id() {
  local wf_name="$1"
  psql_n8n -tAc \
    "SELECT id FROM workflow_entity WHERE name = '${wf_name}' ORDER BY \"updatedAt\" DESC LIMIT 1;" \
    | tr -d '[:space:]'
}

activate_workflow() {
  local wid="$1"
  if docker compose exec -T n8n n8n publish:workflow --id="$wid" >/dev/null 2>&1; then
    echo "    published $wid"
  else
    docker compose exec -T n8n n8n update:workflow --id="$wid" --active=false >/dev/null
    docker compose exec -T n8n n8n update:workflow --id="$wid" --active=true >/dev/null
    echo "    activated $wid"
  fi

  local is_active
  is_active="$(psql_n8n -tAc "SELECT active FROM workflow_entity WHERE id = '$wid';" | tr -d '[:space:]')"
  [[ "$is_active" == "t" ]] || { echo "ERROR: workflow $wid is not active" >&2; exit 1; }
}

# 1. Build credentials JSON
python3 - "$TMP/helpflow-credentials.json" "$MODE" <<'PY'
import json, os, sys

out_path, mode = sys.argv[1], sys.argv[2]
cf_account = os.environ["CLOUDFLARE_ACCOUNT_ID"]
cf_token = os.environ["CLOUDFLARE_API_TOKEN"]
cf_base = f"https://api.cloudflare.com/client/v4/accounts/{cf_account}/ai/v1"

creds = [
    {
        "id": "helpflow-postgres",
        "name": "HelpFlow Postgres",
        "type": "postgres",
        "data": {
            "host": "postgres",
            "port": 5432,
            "database": os.environ.get("POSTGRES_DB", "n8n"),
            "user": os.environ.get("POSTGRES_USER", "n8n"),
            "password": os.environ["POSTGRES_PASSWORD"],
            "ssl": "disable",
        },
    },
    {
        "id": "helpflow-cloudflare-embeddings",
        "name": "HelpFlow Cloudflare Embeddings",
        "type": "openAiApi",
        "data": {"apiKey": cf_token, "url": cf_base},
    },
    {
        "id": "helpflow-cloudflare-bearer",
        "name": "HelpFlow Cloudflare Bearer",
        "type": "httpHeaderAuth",
        "data": {"name": "Authorization", "value": f"Bearer {cf_token}"},
    },
    {
        "id": "helpflow-admin-token",
        "name": "HelpFlow Admin Token",
        "type": "httpHeaderAuth",
        "data": {"name": "x-helpflow-admin-token", "value": os.environ["HELPFLOW_ADMIN_TOKEN"]},
    },
]

if mode != "base":
    creds.extend([
        {
            "id": "helpflow-groq",
            "name": "HelpFlow Groq",
            "type": "httpHeaderAuth",
            "data": {"name": "Authorization", "value": f"Bearer {os.environ['GROQ_API_KEY']}"},
        },
        {
            "id": "helpflow-openrouter",
            "name": "HelpFlow OpenRouter",
            "type": "httpHeaderAuth",
            "data": {"name": "Authorization", "value": f"Bearer {os.environ['OPENROUTER_API_KEY']}"},
        },
        {
            "id": "helpflow-reviewer-token",
            "name": "HelpFlow Reviewer Token",
            "type": "httpHeaderAuth",
            "data": {"name": "x-helpflow-reviewer-token", "value": os.environ["HELPFLOW_REVIEWER_TOKEN"]},
        },
    ])

with open(out_path, "w", encoding="utf-8") as fh:
    json.dump(creds, fh, indent=2)
PY

# 2. Prepare workflow JSONs
WF_FILES=()
if [[ "$MODE" != "chat" ]]; then
  sed "s|__CF_ACCOUNT_ID__|${CLOUDFLARE_ACCOUNT_ID}|g" \
    workflows/00-kb-ingest.json > "$TMP/00-kb-ingest.json"
  python3 -m json.tool "$TMP/00-kb-ingest.json" >/dev/null
  WF_FILES+=("$TMP/00-kb-ingest.json")
fi

if [[ "$MODE" != "base" ]]; then
  sed -e "s|__GROQ_MODEL__|${GROQ_MODEL}|g" \
      -e "s|__OPENROUTER_MODEL__|${OPENROUTER_MODEL}|g" \
      -e "s|__CF_ACCOUNT_ID__|${CLOUDFLARE_ACCOUNT_ID}|g" \
      workflows/01-chat-intake-triage.json > "$TMP/01-chat-intake-triage.json"
  sed -e "s|__GROQ_MODEL__|${GROQ_MODEL}|g" \
      -e "s|__CF_ACCOUNT_ID__|${CLOUDFLARE_ACCOUNT_ID}|g" \
      workflows/02-retrieve-draft-answer.json > "$TMP/02-retrieve-draft-answer.json"
  cp workflows/03-escalation-review.json "$TMP/03-escalation-review.json"
  cp workflows/04-feedback-resolution.json "$TMP/04-feedback-resolution.json"
  cp workflows/05-errors-health.json "$TMP/05-errors-health.json"

  for f in "$TMP/05-errors-health.json" "$TMP/04-feedback-resolution.json" "$TMP/02-retrieve-draft-answer.json" "$TMP/03-escalation-review.json" "$TMP/01-chat-intake-triage.json"; do
    python3 -m json.tool "$f" >/dev/null
    WF_FILES+=("$f")
  done
fi

# 3. Copy & import credentials and workflows
echo "==> Copying files into n8n container"
docker compose cp "$TMP/helpflow-credentials.json" n8n:/tmp/helpflow-credentials.json
for f in "${WF_FILES[@]}"; do
  docker compose cp "$f" "n8n:/tmp/$(basename "$f")"
done

echo "==> Importing credentials"
docker compose exec -T n8n n8n import:credentials --input=/tmp/helpflow-credentials.json --decrypted

for f in "${WF_FILES[@]}"; do
  base_name="$(basename "$f")"
  echo "==> Importing $base_name"
  docker compose exec -T n8n n8n import:workflow --input="/tmp/${base_name}"
done

# 4. Activate workflows
declare -a WF_NAMES=()
if [[ "$MODE" != "chat" ]]; then
  WF_NAMES+=("WF-00 | KB Ingest and Reindex Articles")
fi
if [[ "$MODE" != "base" ]]; then
  WF_NAMES+=(
    "WF-05 | Errors, Retries, and Health"
    "WF-04 | Feedback and Resolution"
    "WF-02 | Retrieve and Draft Answer"
    "WF-03 | Escalate and Request Review"
    "WF-01 | Chat Intake and Ticket Triage"
  )
fi

echo "==> Activating workflows"
for wf_name in "${WF_NAMES[@]}"; do
  wid="$(resolve_workflow_id "$wf_name")"
  [[ -n "$wid" ]] || { echo "ERROR: workflow not found in DB: $wf_name" >&2; exit 1; }
  echo "    $wf_name -> $wid"
  activate_workflow "$wid"
done

# 5. Single restart so production webhooks register cleanly
echo "==> Restarting n8n to register webhooks"
docker compose restart n8n >/dev/null
wait_health

# Clean up preflight/health check noise if any occurred during startup
psql_n8n -c "DELETE FROM helpflow.ops_error_log WHERE error_message ILIKE '%ticket_ref is required%' AND occurred_at > now() - interval '10 minutes';" >/dev/null 2>&1 || true

echo "OK: import and activation complete (${BASE_URL})."