# 0304: Where a customer's setup issue lives (#4405)
<!-- Index: 0304 Customer setup repo || one private repo per customer, the customer invited by GitHub user name -->
Topics: security wiki-and-docs

Part of #1199.

## Context
The quickstart sends the customer to "your setup issue page". The private board repo cannot be shared with a customer (they would see every card), and the public repo must never hold a filled issue. So the place sets what each customer can see.

## Options
1. **One private repo per customer, in the operator's own account**, customer invited as collaborator. The customer sees only their repo. GitHub gives a collaborator on a personal-account private repo write access only; read-only is not available (GitHub docs, "Permission levels for a personal account repository"). Write lets them edit or close issues in that repo, which holds only their issue.
2. **One private repo per customer in an organization**, customer given the Read role: can open issues and comment, edit their own comments; Triage adds close/assign/label for all issues (GitHub docs, "Repository roles for an organization"). Least rights, but needs an organization to exist and be paid for private repos: a decision for the user.
3. **The private board repo**: the customer would see all cards. Rejected.
4. **E-mail only**: no account needed, but no shared page, no comment record, and the quickstart and stuck-point tooling expect an issue.

## Choice
Option 1 now. Needs only what exists today (a GitHub user name from the customer). If an organization is later created, move to option 2 with the Read role; that needs a new record superseding this one.

## Why
Smallest step that keeps customers apart. The extra write right is limited to one repo that holds only that customer's own issue and comments; the acceptance record is kept in the private log (not in the issue), so editing the issue cannot change it.

## Operator cost
Per customer: make a repo, invite, open the issue. Removing the collaborator or deleting the repo undoes it (see [customer-setup-issue](../howto/customer-setup-issue.md)).
