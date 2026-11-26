# HelpFlow — n8n deployment image for Render Free.
#
# Pinned to a concrete tag (matches N8N_IMAGE in .env.example) so local and
# Render stay on the same n8n version.
#
# Design constraints:
#   * No persistent disk is assumed. Render Free instances do not have one.
#   * All durable state lives in Neon PostgreSQL (DB_TYPE=postgresdb).
#   * Do not COPY local files into /home/node/.n8n (ephemeral on Render).
#   * Do not bake secrets into the image.

FROM docker.n8n.io/n8nio/n8n:2.43.7

ENV N8N_USER_FOLDER=/home/node/.n8n \
    N8N_DIAGNOSTICS_ENABLED=false \
    N8N_PERSONALIZATION_ENABLED=false \
    N8N_VERSION_NOTIFICATIONS_ENABLED=false \
    N8N_BLOCK_ENV_ACCESS_IN_NODE=true \
    N8N_ENFORCE_SETTINGS_FILE_PERMISSIONS=true \
    N8N_COMMUNITY_PACKAGES_ENABLED=false \
    EXECUTIONS_DATA_PRUNE=true \
    EXECUTIONS_DATA_MAX_AGE=168 \
    EXECUTIONS_DATA_PRUNE_MAX_COUNT=50000 \
    N8N_PROXY_HOPS=1 \
    N8N_SECURE_COOKIE=true \
    GENERIC_TIMEZONE=Africa/Tunis

EXPOSE 5678

HEALTHCHECK --interval=30s --timeout=5s --start-period=60s --retries=3 \
  CMD wget -qO- http://127.0.0.1:5678/healthz >/dev/null || exit 1