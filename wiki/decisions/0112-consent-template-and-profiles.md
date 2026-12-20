# 0112: consent page = one template + one profile file per access level (#1237)
<!-- Index: 0112 Consent page = template + access profiles (#1237) -->

Status: accepted (manager review of the PR; no boundary change: the no-billing terms are today's terms)

## Context
The assisted-setup consent page ([#1204](../legal/assisted-setup-consent.md)) is one hand-written file. To allow billing for a customer who asks, the whole page would be rewritten, and the browser runner (plan phase 2.3) would need its own copy of the allow and deny lists that could drift from what the customer signed.

## Options
- (a) Keep one page, copy and edit it per customer.
- (b) Template with blanks plus one JSON profile per level, rendered by a small tool (stdlib `string.Template`).
- (c) Same, with Jinja2.

## Choice
(b). Template `wiki/legal/assisted-setup-consent.template.md`; profiles `wiki/legal/consent-profiles/NAME.json` (`profile`, `version`, `allowed_actions`, `denied_actions`, `allowed_pages`, `time_box_minutes`, `retention_days`, `plain_summary`); `tools/render-consent`. Two profiles: `no-billing` (default, today's terms) and `full-control` (draft, needs the user's yes before first use). The published page is the rendered `no-billing` output; `--check` fails when it is stale. Acceptance text: `I accept terms PROFILE vVERSION sha256:FIRST12`; the private log keeps profile, version and full hash. The runner reads its lists from the same JSON.

## Why
- MSA plus scope schedule: common terms stay fixed text, only the schedule changes, so a reviewer reads one short profile.
- One source for page and runner: what the customer signed is what is enforced.
- Hash of the rendered text pins the exact wording; same input gives the same hash.
- (c) adds a third-party dependency to vet (inventory, review, updates); `string.Template` has no logic to hide in a template and is already in Python.
- Fail on a blank without a key and on a key nobody uses: a typo cannot silently drop a clause or leave a dead setting.
