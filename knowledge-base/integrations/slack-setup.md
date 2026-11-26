---
id: slack-setup
title: Connect Slack to a workspace
version: 1
status: active
category: integrations
last_reviewed: 2026-10-18
source_url: https://help.orbitdesk.invalid/slack-setup
---

# Connect Slack to a workspace

OrbitDesk can post workspace activity to a Slack channel and let members
create records from Slack messages. Slack integration is available on the
Team and Business plans.

## Prerequisites

- A Slack workspace where you can install apps.
- An OrbitDesk workspace where you are Owner or Admin.

## Steps

1. Open **Settings → Integrations → Slack**.
2. Click **Connect Slack**.
3. Choose the Slack workspace and click **Allow**.
4. Choose a default channel for activity.
5. Choose whether Slack members can create records.
6. Click **Save**.

## Test the connection

1. In OrbitDesk, open the activity page and post a short note.
2. Confirm the note appears in the configured Slack channel.

## Disconnect

1. Open **Settings → Integrations → Slack**.
2. Click **Disconnect**.
3. Optional: in Slack, remove the OrbitDesk app from the workspace.

## If the connection fails

1. Confirm you installed the app in the same Slack workspace you chose in
   OrbitDesk.
2. Confirm your Slack admin has not blocked third-party apps.
3. If the connection succeeds but no messages arrive, see "Common
   synchronization failures".
