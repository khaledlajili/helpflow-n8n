#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if [[ ! -f .env ]]; then
  echo "ERROR: .env not found. Run ./scripts/generate-env.sh first." >&2
  exit 1
fi

set -a; . ./.env; set +a
PORT="${N8N_PORT:-5678}"

docker compose config --quiet
docker compose up -d --wait

echo "n8n is up at http://127.0.0.1:${PORT}"
echo "Chat webhook: http://127.0.0.1:${PORT}/webhook/a1b2c3d4-e5f6-4789-9abc-def012345678/chat"