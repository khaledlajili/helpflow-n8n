#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

[[ -f .env ]] && { set -a; . ./.env; set +a; }
PG_USER="${POSTGRES_USER:-n8n}"
PG_DB="${POSTGRES_DB:-n8n}"

if ! docker compose ps --status running --services 2>/dev/null | grep -qx "postgres"; then
  echo "ERROR: postgres service is not running. Start it first." >&2
  exit 1
fi

run_sql() {
  docker compose exec -T postgres psql -v ON_ERROR_STOP=1 -U "$PG_USER" -d "$PG_DB" "$@"
}

echo "==> Applying database/schema.sql"
run_sql < database/schema.sql

echo "==> Tables in helpflow schema"
run_sql -Atc "SELECT table_name FROM information_schema.tables WHERE table_schema = 'helpflow' ORDER BY table_name;"

echo "==> Vector table"
run_sql -Atc "SELECT column_name, data_type, udt_name FROM information_schema.columns WHERE table_schema = 'public' AND table_name = 'helpflow_kb_chunks' ORDER BY ordinal_position;"

echo "Done."