---
id: failed-payment
title: Failed payment troubleshooting
version: 1
status: active
category: billing
last_reviewed: 2026-10-18
source_url: https://help.orbitdesk.invalid/failed-payment
---

# Failed payment troubleshooting

If a payment fails, OrbitDesk retries for up to 3 days. During retries the
workspace stays active. If all retries fail, the workspace is downgraded to
Free after a 7-day grace period.

## What to check

1. **Settings → Billing → Payment method**. Confirm the card is current and
   not expired.
2. Confirm your billing address matches the card statement address.
3. If your bank requires 3-D Secure, complete the prompt when it appears.
4. Check the **Invoices** list for the failed attempt and the reason shown
   next to it.

## Retrying the payment

1. Open **Settings → Billing**.
2. Click **Retry payment** next to the failed invoice.

A single retry charges the same amount. Do not retry repeatedly.

## When to escalate

If a retry fails or if you see **two charges** for the same period, open a
ticket with the subject "Billing dispute". **Do not** assume a refund was
issued. The demo never infers refunds, and billing disputes are always routed
to a human. See "When to escalate".
