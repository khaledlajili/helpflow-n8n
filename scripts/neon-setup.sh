#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if [[ ! -f .env ]]; then
  echo "ERROR: .env not found." >&2
  exit 1
fi

set -a; . ./.env; set +a

: "${NEON_DATABASE_URL_DIRECT:?NEON_DATABASE_URL_DIRECT missing in .env}"

case "$NEON_DATABASE_URL_DIRECT" in
  *replace-me*|"")
    echo "ERROR: NEON_DATABASE_URL_DIRECT is still a placeholder in .env" >&2
    exit 1
    ;;
  *-pooler*)
    echo "ERROR: use the DIRECT (non-pooler) URL for NEON_DATABASE_URL_DIRECT" >&2
    exit 1
    ;;
  *sslmode=require*)
    ;;
  *)
    echo "WARNING: NEON_DATABASE_URL_DIRECT has no sslmode=require; Neon requires TLS" >&2
    ;;
esac

if command -v psql >/dev/null 2>&1; then
  PSQL=(psql "$NEON_DATABASE_URL_DIRECT" -v ON_ERROR_STOP=1)
else
  PSQL=(docker compose exec -T postgres psql "$NEON_DATABASE_URL_DIRECT" -v ON_ERROR_STOP=1)
fi

echo "==> Applying database/schema.sql to Neon"
"${PSQL[@]}" < database/schema.sql

echo "==> Verifying Neon schema"
"${PSQL[@]}" -Atc "
  SELECT 'extensions', COALESCE(string_agg(extname, ',' ORDER BY extname), '')
  FROM pg_extension
  WHERE extname IN ('vector', 'pgcrypto')
  UNION ALL
  SELECT 'helpflow_tables', count(*)::text
  FROM information_schema.tables
  WHERE table_schema = 'helpflow'
  UNION ALL
  SELECT 'kb_documents', count(*)::text
  FROM helpflow.kb_documents;
"

echo "Done. Neon database is ready."