---
id: known-issues
title: Known issues and workarounds
version: 1
status: active
category: bug_or_outage
last_reviewed: 2026-10-18
source_url: https://help.orbitdesk.invalid/known-issues
---

# Known issues and workarounds

This page lists confirmed issues with a workaround. It is updated when an
issue is verified as fixed.

## Issue: CSV import drops the last row if the file has no trailing newline

**Workaround**: add a newline at the end of the file before importing.

## Issue: Slack posts from OrbitDesk show the wrong workspace name

**Workaround**: reconnect Slack. See "Connect Slack to a workspace".

## Issue: Google Calendar events appear in the wrong time zone

**Workaround**: set the calendar's time zone to the workspace's time zone in
**Settings → Integrations → Google Calendar → Advanced**.

## Issue: Webhook deliveries stop after 5 non-2xx responses

Not a bug — the webhook is disabled by design. See "Webhook integration
basics". Re-enable after fixing the endpoint.

## Issue: "Session expired" loop on Safari with strict tracking prevention

**Workaround**: in Safari settings, allow cross-site tracking for the
OrbitDesk domain, or use another supported browser.

## Reporting a new issue

1. Confirm the issue is not listed above.
2. Open a ticket with the subject "Bug: <short description>".
3. Include the browser and OS, the exact steps, and the expected vs actual
   behavior.

A human reviewer checks new bug reports. Do not include personal data.
