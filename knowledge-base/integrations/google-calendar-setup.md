---
id: google-calendar-setup
title: Connect Google Calendar
version: 1
status: active
category: integrations
last_reviewed: 2026-10-18
source_url: https://help.orbitdesk.invalid/google-calendar-setup
---

# Connect Google Calendar

Team and Business plans can sync due dates and reminders to a Google Calendar.
The integration is **one-way** from OrbitDesk to Google Calendar.

## Prerequisites

- A Google account that owns (or can create) a dedicated calendar.
- An OrbitDesk workspace where you are Owner or Admin.

## Steps

1. Open **Settings → Integrations → Google Calendar**.
2. Click **Connect Google Calendar**.
3. Sign in with the Google account that owns the calendar.
4. Grant read/write access to the calendar.
5. Choose which OrbitDesk projects should sync to this calendar.
6. Click **Save**.

## Test the connection

1. In OrbitDesk, set a due date on a record in a synced project.
2. Open the calendar in Google Calendar and confirm the event appears within
   a few minutes.

## Disconnect

1. Open **Settings → Integrations → Google Calendar**.
2. Click **Disconnect**.
3. Optional: in Google Calendar, revoke OrbitDesk in your account's app
   permissions.

## If events do not appear

1. Confirm the project is still in the synced list.
2. Confirm the due date is on or after today. Past dates are not backfilled.
3. If it still fails, see "Common synchronization failures".
