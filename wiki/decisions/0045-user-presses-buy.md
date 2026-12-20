# 0045: The user presses the final Buy button (#187)
<!-- Index: 0045: The user presses the final Buy button (#187) || accepted -->

Status: accepted 2026-12-12 (the user answered "a" on #187).

## Context
The #187 browser refuses checkout/payment URLs and buy/pay buttons. I built a "per-item yes" check: a GitHub comment by the repo owner, right after my ask naming the exact URL, used once (`check_approval`).

Problem: I post on GitHub with the same account as the user (decision 0010), and the todo app runs as my server user. So any "yes" is something I could technically write myself, for example if a page tricked me with hidden instructions (prompt injection). The check stops honest mistakes, not a forged yes.

## Options
a) Claude fills the cart and stops. The user presses the final button in the login view on the phone. A forged yes cannot help, because no yes unlocks anything.
b) The yes comes from a second GitHub account that only the user logs into.
c) Keep the GitHub yes as built.

## Choice
a.

## Why
- It is the only option where a tricked Claude still cannot spend money: the boundary is a human tap, not data Claude can write.
- b needs a second account and still relies on code Claude can edit; c does not stop a forged yes.

## Consequences
- `control-browser.py` has no override: the `--approved` flag and `check_approval` are removed. Deny-list URLs and buy/pay/delete buttons always exit 3, and the message says the user presses it in the login view.
- The login view (phone) becomes required for any purchase. It is next on #187.
