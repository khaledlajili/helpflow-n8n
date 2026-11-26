---
id: import-export-troubleshooting
title: Import and export troubleshooting
version: 1
status: active
category: bug_or_outage
last_reviewed: 2026-10-18
source_url: https://help.orbitdesk.invalid/import-export-troubleshooting
---

# Import and export troubleshooting

If a CSV or JSON import fails, or an export button is missing, work through
the checks below before opening a ticket.

## Import fails immediately

1. Confirm the file is **UTF-8**. Excel on Windows sometimes saves CSV as
   UTF-16, which is rejected.
2. Confirm the header row matches the required columns:
   `id,name,status,owner_email,updated_at`.
3. Confirm there are no blank lines at the top of the file.
4. Confirm the file is under 100 MB. For larger files, split the import.

## Import succeeds but records are missing

1. Open **Settings → Data → Import history**.
2. Find the most recent import and click **Details**.
3. Check the **skipped rows** count and the reason. Common reasons:
   - Duplicate `id` in the file.
   - Invalid `owner_email`.
   - `status` value not in `active`, `archived`, or `pending`.

## The export button is missing

1. Confirm you are signed in as Owner or Admin. Members and Guests do not see
   **Export**.
2. Confirm the browser is not blocking downloads. See "Supported browsers".
3. If the button is still missing, open a ticket with the subject "CSV
   export button missing". Include the browser and a screenshot.

## The exported file looks wrong

1. Confirm you chose the same format (CSV vs JSON) you expect.
2. Open the file in a plain-text editor to confirm the encoding.
3. If columns are shifted, your locale may use commas as decimal separators.
   Re-export using **Settings → Data → Export records → Advanced → Use
   semicolon separator**.
