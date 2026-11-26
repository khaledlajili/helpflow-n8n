---
id: webhook-basics
title: Webhook integration basics
version: 1
status: active
category: integrations
last_reviewed: 2026-10-18
source_url: https://help.orbitdesk.invalid/webhook-basics
---

# Webhook integration basics

Generic webhooks are available on the **Business** plan. A webhook sends a
JSON payload to your endpoint when a selected event occurs in the workspace.

## Create a webhook

1. Open **Settings → Integrations → Webhooks**.
2. Click **Add webhook**.
3. Enter the **HTTPS** endpoint URL.
4. Choose one or more events: `record.created`, `record.updated`,
   `record.deleted`, `member.added`.
5. Click **Create**. A signing secret is shown **once**. Store it securely.

## Payload

Every request is a `POST` with:

- Header `X-OrbitDesk-Signature: sha256=<hex>` (HMAC of the body with the
  signing secret).
- Header `Content-Type: application/json`.
- Body: `{"event": "...", "workspace_id": "...", "occurred_at": "...", "data": {...}}`.

Verify the signature on your side before trusting the body.

## Retries

If your endpoint returns a non-2xx response, OrbitDesk retries with
exponential backoff up to 5 times over 30 minutes. After 5 failures the
webhook is disabled.

## Security

- Only **HTTPS** endpoints are accepted.
- Do not put secrets in the URL. Use the signature header.
- If you rotate the signing secret, update your endpoint before the old
  secret expires.
