---
id: sync-failures
title: Common synchronization failures
version: 1
status: active
category: integrations
last_reviewed: 2026-10-18
source_url: https://help.orbitdesk.invalid/sync-failures
---

# Common synchronization failures

This article covers the most common reasons an integration stops syncing.
It applies to Slack, Google Calendar, and generic webhooks.

## 1. Credential expired or revoked

**Symptom**: the integration shows "Needs reconnection".

**Fix**:

1. Open **Settings → Integrations**.
2. Click the affected integration.
3. Click **Reconnect** and complete the provider flow.

## 2. Provider-side permission change

**Symptom**: sync succeeds in OrbitDesk but no data arrives at the provider.

**Fix**:

1. In the provider (Slack admin, Google Workspace admin), confirm the
   OrbitDesk app still has the permissions it had at install time.
2. If permissions were reduced, reinstall the app from the provider.

## 3. Endpoint returning errors

**Symptom**: webhook is disabled after repeated non-2xx responses.

**Fix**:

1. Open **Settings → Integrations → Webhooks**.
2. Check the **Recent deliveries** list for the last error code.
3. Fix the endpoint, then click **Enable** to resume deliveries.

## 4. Rate limit hit

**Symptom**: sync is slow or intermittent during busy periods.

**Fix**: reduce event volume, or narrow the events subscribed. See
"Webhook integration basics".

## 5. Still failing

Open a ticket with the subject "Sync failure". Include the integration name,
when it last worked, and the error text shown in the UI. **Do not** paste
provider tokens.
