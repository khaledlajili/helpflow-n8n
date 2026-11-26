---
id: service-status
title: Service status and incident communication
version: 1
status: active
category: bug_or_outage
last_reviewed: 2026-10-18
source_url: https://help.orbitdesk.invalid/service-status
---

# Service status and incident communication

This article describes how the fictional OrbitDesk communicates incidents and
what to do during an outage.

## Where status is published

- **Status page**: fictional URL, published at
  `https://status.orbitdesk.invalid` (demo placeholder, does not resolve).
- **In-app banner**: shown at the top of the workspace when the app can reach
  the status API.

## How to report a suspected outage

1. Open the status page and confirm no incident is already published.
2. If nothing is published but the app is broken for multiple people, open a
   ticket with the subject "Possible outage".
3. Include the time you first noticed, the affected feature (login, records,
   integrations), and whether the issue affects one workspace or several.

## During a published incident

- Follow the status page for updates.
- Do not open duplicate tickets for the same incident.
- Do not ask for a personal update. Status updates are posted to the status
  page.

## What the demo will not do

This demo **does not** commit to an uptime target, a response SLA, or a
resolution time. Any such question is escalated. See "When to escalate".
