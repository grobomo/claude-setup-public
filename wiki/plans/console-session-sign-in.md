# Plan: how a survey or change session signs in to the provider console (#3965, pin of #1199)
<!-- Index: Console session sign-in (#3965) || proposed; compares three ways to sign in and picks one -->

Status: proposed. Nothing here is built. Parent: [new-customer-deploy](new-customer-deploy.md); access rules: [0109](../decisions/0109-provider-console-access.md); credential drop: [customer-credential-drop](customer-credential-drop.md).

## Goal
A survey or change session of the console runner ([modules/console-runner](../../modules/console-runner/README.md)) must get past the provider's sign-in page without Claude, a worker or a log ever holding the secret, and without the runner clicking anything on that page that is not the sign-in.

## Options
Three ways, compared on the five points that matter.

| | A. Credential file, typed by the runner | B. Customer signs in through a live login view | C. Scoped API token |
|---|---|---|---|
| What it is | the step 3 file of [assisted-console-run](../howto/assisted-console-run.md) (credential_intake.py, mode 0600 on a tmpfs) is mounted read-only into the box; the runner types it into the login form | the customer opens a view of the box's browser on their phone or PC and types the login and MFA themselves; the runner only watches | the customer makes a token limited to one server; no browser login at all, the runner calls the provider API |
| Who can read the secret | the runner user and root; the box sees it read-only; Claude and workers cannot (0700 dir). Typed once into the page, masked in the log | the customer only; our server never holds it. The live view shows the page, so it must hide the password field | the runner user and root; same file path as A, but the token is limited by the provider |
| MFA | the customer approves the push or code on their own device; Claude never holds a TOTP seed (0109). The runner waits on the MFA page | the customer types the MFA code in the view: nothing waits on a push | usually none (a token skips MFA); that is the provider's choice and the customer's risk |
| Deny list on the sign-in page | needed: the runner may click only the sign-in button; "forgot password", "sign up", SSO and "create account" labels are denied and stop the session | needed for the runner's own later clicks; the customer's taps in the view are not the runner's, so the view must be input-only for the login page and read-only afterwards | not applicable to the page; the API calls are an allow list of endpoints instead |
| Deletion after the time box | root deletes the file at 2 h or on stop (credential_intake.py delete, ExecStopPost); the customer changes the password after | nothing of ours to delete; the session cookie in the box dies with the container | root deletes the file at 2 h; the customer revokes the token after |
| Secret test | the fake-password test of the parent plan: search log, screenshots (OCR, [0257](../decisions/0257-ocr-screenshot-secret-test.md)) and files for the value: zero hits | the view's stream and any frame must not carry the typed characters; test with a fake login typed by a fake customer | the token must be absent from log, argv, env and files |
| Customer effort | give us the login once (drop file) | be online and type, twice | make a token in the provider panel; not every provider has scoped tokens |
| Built today | yes: intake, time box, masked typing, deny list (practice run) | no: needs the live view ([browser-live-view](browser-live-view.md)) to accept input | no: the runner has no API driver |

## Choice
Option A for now. Reasons:
- It is already built and tested against the fake console: intake, time box, masked typing and the deny list exist, so only the sign-in step is missing.
- B is the best for secrecy but needs an input path in the live view, which the live view plans keep view-only on purpose; it is the target for a later phase, not the first.
- C is the least harmful when the provider offers it, but many do not, and 0109 asks for the same locks in every mode, so it is not a way around the sign-in work. It is tried first for any customer whose provider has one (0109); the runner would use it through A's file path.
- MFA stays with the customer in every option.

## Phases
1. Sign-in step in the runner: after the target lock, the runner types the credential from the read-only mounted file into the login form fields named in the provider profile, clicks only the profile's sign-in label, then waits for the customer's MFA approval with a timeout. Tests: fake console with a login page and an MFA wait; a wrong label and each denied label (forgot password, sign up, SSO) stop the session; the file is not readable from the box except through the mount.
2. Deny list for the sign-in page: add the sign-in page labels to every provider profile and a check that a profile without them is refused. Tests: profile check fails without them; decoy page with a "forgot password" button stops the session.
3. Secret test for the sign-in: fake password and fake MFA code; search log, shots (OCR) and files; zero hits. Test fails if the typed value is in any file (mutation: stop masking).
4. Deletion check: after the time box and after stop, the file and any tmpfs copy are gone, and the audit line exists. Test: the fake clock passes 2 h.
5. Later, on the user's decision: option B input path in the live view, with its own plan and decision record; and an API driver for option C.

## Progress
What is built on main, per phase (the plan stays proposed until the user accepts it).
- Phase 1, sign-in step: `sign_in.py` (#4040, installed #4095), sign-in page and MFA wait on the fake console (#4003), real Chromium through the driver (#4079), survey and change sessions take `--credential` (#4143, #4196), end-to-end survey chain test (#4204) and signed change after a signed survey (#3783); the operator page's steps 5 and 8 pass `--credential` and `--sign-in-user` (tests/test_assisted_console_run_doc.sh).
- Phase 2, deny list: the profile's `sign_in` block with its own deny and page (#4021, #4096); decoy buttons stop the session (tests/test_console_sign_in.sh).
- Phase 3, secret test: the password is in no file, sink line or reason after any end (#3761, tests/test_console_sign_in_secret.sh; partial step of #1199: it covers only the sign-in secret check, not the new-VPS setup practice).
- Phase 4, deletion check: the time box ends the MFA wait and deletes the file (#4161); a stop deleting the file is PR 3753; the read-only mount is #4207.
- Phase 5 waits for the user (see Open).

## Open
- Does the user want B built, given that it needs input in the live view?
- Which providers offer a scoped token that can add an SSH key, for option C.
