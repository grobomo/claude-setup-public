# Legal drafts: consent and terms (not legal advice)

All pages here are drafts that need a lawyer before use with real customers.

## Consent page: template + access profiles (#1237)
- `assisted-setup-consent.md` is generated. Do not edit it: edit the template or a profile, then run `tools/render-consent no-billing --out wiki/legal/assisted-setup-consent.md`.
- `assisted-setup-consent.template.md`: the fixed common terms, with blanks written `$name`.
- `consent-profiles/NAME.json`: one file per access level. Keys: `profile` (same as the file name), `version`, `date` (when that version was set), `allowed_actions`, `denied_actions`, `allowed_pages` (lists), `time_box_minutes`, `retention_days`, `plain_summary`. Every key must be used by the template and every blank needs a key.
- Profiles: `no-billing` (default; today's terms), `full-control` (billing allowed, each change still one approved line; draft, needs the user's yes before first use).
- `tools/render-consent PROFILE` prints the sha256 and the acceptance text `I accept terms PROFILE vVERSION sha256:FIRST12`; `--text` prints the page; `--check` renders all profiles and checks the published page is current (run by `tools/run-local-tests`).
- `tools/record-terms-acceptance --issue REF --log FILE --line TEXT` (#3608):  The page must be pinned in `terms-versions.txt` (#4501: one `VERSION SHA256` line per version, test `tests/test_terms_version_pin.sh`); an unpinned page exits 2. checks TEXT is `I accept terms vN` for the Version line of the terms page, then appends one JSON line (version, full sha256, issue) to FILE. Instead of `--line TEXT`, `--from USER` (#4426) with `--issue OWNER/REPO#N` reads the issue comments (gh api, env GH_CMD) and records when a comment by USER, trimmed, is exactly that line; the earliest such comment counts, and the entry also keeps its `login`, `comment_id` and `created_at` (#5066); a comment by anyone else never counts; a near miss (case, curly quotes, trailing period) exits 2 and shows the text found and expected; no such comment exits 1. Same FILE rules and exit codes as the consent tool. Page use: [customer-setup-issue](../howto/customer-setup-issue.md).
- `tools/record-consent-acceptance --profile NAME --issue REF --log FILE --line TEXT` (#3603): checks TEXT equals the acceptance line `tools/render-consent NAME` prints, then appends one JSON line (profile, version, full sha256, issue) to FILE. Prefer `--from USER` (#4740) instead of `--line`, with `--issue OWNER/REPO#N`: it reads the issue comments (gh api, env GH_CMD) and records only a comment by USER (the customer's login) whose trimmed body is exactly that line, and the entry also keeps that comment's login, comment_id and created_at; a comment by anyone else never counts, a near miss exits 2 and shows both texts, no such comment exits 1. The console run uses `--from` (step 4 of [assisted-console-run](../howto/assisted-console-run.md)). FILE must be outside the repo and not a symlink; it is created 0600. A repeat appends nothing. Exit 2 on a wrong line, bad FILE or unknown profile. Test: `tests/test_record_consent_acceptance.sh`.
- `tools/forget-customer-records --issue REF --log FILE [--log FILE] [--dry-run]` (#3746): deletes every line of REF from the acceptance logs, prints `removed N lines from FILE` per log; `--dry-run` writes nothing. Same FILE rules (exit 2, nothing changed). Steps for every kept item: [customer deletion request](../howto/customer-deletion-request.md). Test: `tests/test_forget_customer_records.sh`.
- `tools/forget-customer-records --find TEXT --in DIR` (#3807): lists the files under DIR that hold TEXT and prints `found N files`; changes nothing; exit 1 when files are listed, 0 when none, 2 for DIR in the repo or a symlink or empty TEXT. Used by the Action log, Page-text files and Server IPs checks.
- To add a level: copy a profile, change the values, bump `version` when any wording changes, run `--check`. A change of wording means a new version and a new hash: customers accept a version, not a moving page.
- The browser runner (plan phase 2.3) reads its allow and deny lists from the same profile JSON.
- Tests: `tests/test_render_consent.sh`, `tests/test_assisted_setup_consent.sh`.
- Decision: [0112](../decisions/0112-consent-template-and-profiles.md).

Other pages: [terms and risks](terms-and-risks.md).

## Customer how-tos (#1199)
Every page below is reached from here; `tests/test_customer_howtos_linked.sh` fails when one is left out.
- [Quickstart](../howto/customer-quickstart.md): the customer's own guide.
- [Setup issue](../howto/customer-setup-issue.md): the private issue and the acceptance records.
- [Assisted console run](../howto/assisted-console-run.md): the survey and change sessions, step by step.
- [Console provider profile](../howto/console-provider-profile.md): write and check a provider's profile.
- [Undo an assisted session](../howto/customer-undo-assisted-session.md): what the customer removes afterwards.
- [Backup](../howto/customer-backup.md): snapshot, check and restore your VPS before step 10.
- [Check the export files](../howto/customer-check-session-export.md): check the two files of an assisted run.
- [Deletion request](../howto/customer-deletion-request.md): delete one customer's records.

