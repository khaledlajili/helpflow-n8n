---
id: roles-and-permissions
title: Roles and permissions
version: 1
status: active
category: product_how_to
last_reviewed: 2026-10-18
source_url: https://help.orbitdesk.invalid/roles-and-permissions
---

# Roles and permissions

Each workspace has four roles. Roles are assigned when a member is invited and
can be changed later by an Owner.

## Roles

| Role | Can do |
|---|---|
| Owner | Everything, including billing and deleting the workspace. |
| Admin | Manage members and records. Cannot change billing. |
| Member | Create and edit records. Cannot manage members or billing. |
| Guest | Read-only access to assigned projects. |

## Change a member's role

1. Open **Settings → Members**.
2. Click the role next to the member's name.
3. Choose the new role.
4. Confirm.

Promotion to **Owner** requires an existing Owner's confirmation.

## Remove a member

1. Open **Settings → Members**.
2. Click **Remove** next to the member.
3. Confirm.

## Notes

- Every workspace must have at least one Owner.
- Removing a member does not delete their records. Records are owned by the
  workspace, not by the member.
- For destructive actions such as deleting a workspace, see the escalation
  policy — this demo never executes them automatically.
