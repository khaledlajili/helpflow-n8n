---
id: privacy-and-retention
title: Privacy and data retention (demo policy)
version: 1
status: active
category: data_privacy_or_deletion
last_reviewed: 2026-10-18
source_url: https://help.orbitdesk.invalid/privacy-and-retention
---

# Privacy and data retention (demo policy)

This article describes the **fictional** OrbitDesk retention policy used by
the HelpFlow portfolio demo. It is not a real company's policy.

## What OrbitDesk stores

- **Workspace records**: your data, until you delete it.
- **Activity log**: retained for 90 days.
- **Deleted records**: soft-deleted for 30 days, then permanently removed.
- **Backups**: retained for 14 days.

## What this demo stores

- Redacted chat messages, ticket metadata, and triage decisions.
- Drafts and reviewer decisions on tickets.
- No real customer data. No payment details. No passwords.

## Where data is processed

See `docs/PRIVACY.md` in the repository for the full list of third-party
processors used by the demo (Groq, OpenRouter, Cloudflare, Neon, Render).

## Your rights (real deployment)

In a real deployment you would have the right to access, correct, and delete
your data. In this **demo**, deletion requests can be filed by opening an
issue in the GitHub repository; the maintainer will remove the corresponding
synthetic records.

## What the demo will not do

- It will not infer your retention period from a different company's policy.
- It will not promise a legal outcome. Any such question is escalated. See
  "When to escalate".
