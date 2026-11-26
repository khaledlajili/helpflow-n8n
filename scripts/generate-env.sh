#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_FILE="$ROOT/.env"
EXAMPLE_FILE="$ROOT/.env.example"

command -v openssl >/dev/null 2>&1 || { echo "ERROR: openssl is required"; exit 1; }
[[ -f "$EXAMPLE_FILE" ]] || { echo "ERROR: $EXAMPLE_FILE not found"; exit 1; }

if [[ -f "$ENV_FILE" ]]; then
  echo "Refusing to overwrite existing $ENV_FILE"
  exit 1
fi

PG_PASSWORD="$(openssl rand -hex 24)"
ENC_KEY="$(openssl rand -hex 32)"
RENDER_ENC_KEY="$(openssl rand -hex 32)"
ADMIN_TOKEN="$(openssl rand -hex 24)"
REVIEWER_TOKEN="$(openssl rand -hex 24)"

umask 077
cp "$EXAMPLE_FILE" "$ENV_FILE"

python3 - "$ENV_FILE" "$PG_PASSWORD" "$ENC_KEY" "$RENDER_ENC_KEY" "$ADMIN_TOKEN" "$REVIEWER_TOKEN" <<'PY'
import sys
from pathlib import Path

env_path, pg_pw, enc_key, render_enc, admin_tok, rev_tok = sys.argv[1:]
replacements = {
    "POSTGRES_PASSWORD": pg_pw,
    "N8N_ENCRYPTION_KEY": enc_key,
    "RENDER_N8N_ENCRYPTION_KEY": render_enc,
    "HELPFLOW_ADMIN_TOKEN": admin_tok,
    "HELPFLOW_REVIEWER_TOKEN": rev_tok,
}

lines = []
for line in Path(env_path).read_text(encoding="utf-8").splitlines():
    key = line.split("=", 1)[0]
    if key in replacements and "=" in line:
        lines.append(f"{key}={replacements[key]}")
    else:
        lines.append(line)

Path(env_path).write_text("\n".join(lines) + "\n", encoding="utf-8")
PY

chmod 600 "$ENV_FILE"
echo "Created $ENV_FILE from .env.example with generated secrets."
echo "Now edit .env to fill in CLOUDFLARE_*, GROQ_API_KEY, OPENROUTER_API_KEY, and NEON_* values."