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
: "${CLOUDFLARE_ACCOUNT_ID:?CLOUDFLARE_ACCOUNT_ID missing in .env}"

if [[ "$PUBLIC_BASE_URL" == *"replace-me"* || "$CLOUDFLARE_ACCOUNT_ID" == "replace-me" ]]; then
  echo "ERROR: PUBLIC_BASE_URL or CLOUDFLARE_ACCOUNT_ID is still a placeholder in .env" >&2
  exit 1
fi

GROQ_MODEL="${GROQ_MODEL:-openai/gpt-oss-20b}"
OPENROUTER_MODEL="${OPENROUTER_MODEL:-nvidia/nemotron-3-super-120b-a12b:free}"
BASE_NO_SLASH="${PUBLIC_BASE_URL%/}"
OUT="$ROOT/deploy/workflows"

rm -rf "$OUT"
mkdir -p "$OUT"

count=0
for f in workflows/*.json; do
  [[ -e "$f" ]] || continue
  base="$(basename "$f")"
  out="$OUT/$base"

  sed -e "s|__GROQ_MODEL__|${GROQ_MODEL}|g" \
      -e "s|__OPENROUTER_MODEL__|${OPENROUTER_MODEL}|g" \
      -e "s|__CF_ACCOUNT_ID__|${CLOUDFLARE_ACCOUNT_ID}|g" \
      -e "s|http://n8n:5678|${BASE_NO_SLASH}|g" \
      -e "s|http://localhost:5678|${BASE_NO_SLASH}|g" \
      "$f" > "$out"

  python3 -m json.tool "$out" >/dev/null
  count=$((count + 1))
  echo "  exported $base"
done

if grep -rlE 'http://(localhost|n8n):5678' "$OUT" >/dev/null 2>&1; then
  echo "ERROR: exported workflows still contain local n8n URLs:" >&2
  grep -rlE 'http://(localhost|n8n):5678' "$OUT" >&2
  exit 1
fi

echo
echo "Exported $count workflow(s) to deploy/workflows/ using ${BASE_NO_SLASH}"