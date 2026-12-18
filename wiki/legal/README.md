# Legal drafts: consent and terms (not legal advice)

All pages here are drafts that need a lawyer before use with real customers.

## Consent page: template + access profiles (#1237)
- `assisted-setup-consent.md` is generated. Do not edit it: edit the template or a profile, then run `tools/render-consent no-billing --out wiki/legal/assisted-setup-consent.md`.
- `assisted-setup-consent.template.md`: the fixed common terms, with blanks written `$name`.
- `consent-profiles/NAME.json`: one file per access level. Keys: `profile` (same as the file name), `version`, `allowed_actions`, `denied_actions`, `allowed_pages` (lists), `time_box_minutes`, `retention_days`, `plain_summary`. Every key must be used by the template and every blank needs a key.
- Profiles: `no-billing` (default; today's terms), `full-control` (billing allowed, each change still one approved line; draft, needs the user's yes before first use).
- `tools/render-consent PROFILE` prints the sha256 and the acceptance text `I accept terms PROFILE vVERSION sha256:FIRST12`; `--text` prints the page; `--check` renders all profiles and checks the published page is current (run by `tools/run-local-tests`).
- To add a level: copy a profile, change the values, bump `version` when any wording changes, run `--check`. A change of wording means a new version and a new hash: customers accept a version, not a moving page.
- The browser runner (plan phase 2.3) reads its allow and deny lists from the same profile JSON.
- Tests: `tests/test_render_consent.sh`, `tests/test_assisted_setup_consent.sh`.
- Decision: [0112](../decisions/0112-consent-template-and-profiles.md).

Other pages: [terms and risks](terms-and-risks.md).
