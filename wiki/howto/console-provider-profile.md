# Console provider profile: write one and check it
<!-- Index: Console provider profile guide (#3650) || how to write and check a real provider's profile before the first survey -->

A profile is one JSON file that tells the console runner which pages and clicks are allowed at one provider (#1199). The survey and change scripts in `modules/console-runner/` read it. The example is `modules/console-runner/providers/fake-console.json`.

A real profile is kept only in the private wiki, never in this repo. Before the first survey, copy it to a scratch file and check it:

```
python3 -I \
  tools/check-console-provider \
  PROFILE.json
```

Exit 0 prints one line, `profile ok NAME 7 keys`. Exit 2 prints one line that names the bad key. The tool writes no file and opens no page. Fix the file and run it again until it exits 0.

In a value, `{base}` is the console address and `{server_id}` is the customer's server id. Both are filled in at run time.

## `provider`
A short name for the log, a non-empty string. Nothing reads it for a decision.

## `server_url`
The page the run opens first. It must hold `{base}` and `{server_id}`, so the run can only open the customer's server.

## `allow_pages`
A list of regexes; a page must match one or the run stops. Each entry holds `{server_id}` and ends in `$`, so no other server and no longer path matches.

## `net_allow`
A list of regexes for network requests; any request that matches none is blocked. Each must be a valid regex after the fill.

## `deny_labels`
Button and link texts the run never clicks, for example the ones that delete or reset. It must not be empty: an empty list allows every click.

## `target_keys`
The facts the page must show about the target. It must be exactly `server_id`, `ip` and `hostname`: the run stops when the page shows a different value for one.

## `add_ssh_key`
The one change the run may make. It needs a `label` (the button text) and a `field` (the name of the key input).

## `logout_url`
Optional. The page the run opens to end the session. It must hold `{base}`, and after the fill it must match one `net_allow` entry (a full match, like the run), or the run could not reach it. The tool refuses a value that is not a string, has no `{base}`, or matches no `net_allow` entry. A profile without it stays valid.

## `sign_in`
Optional for now. The login step of the run (plan: wiki/plans/console-session-sign-in.md). An object with:
- `page`: the sign-in page URL. It must hold `{base}`, and after the fill it must match one `net_allow` entry (the same rule as `logout_url`), or the driver would block the page.
- `user_field` and `password_field`: the names of the two login inputs. They must differ.
- `label`: the one button text the run clicks to sign in.
- `deny_labels`: the sign-in page texts the run never clicks. It must not be empty and must not hold `label`.
- `mfa_wait_s`: seconds to wait for the customer to approve the sign-in, a whole number from 1 to 900.

The tool refuses a block that breaks one rule, or holds any other key, with one line that names `sign_in`. A profile without the block stays valid, but a survey or change run with `--credential` refuses it ("no sign_in block in the profile", exit 2, no log; #4143, #4196).

## `terms_review`
Required when the profile has a `sign_in` block (#4645), optional otherwise (checked when present). The record of the [provider terms review](provider-terms-review.md), so no scripted sign-in runs before the terms were read. An object with:
- `date`: the day of the review, a real date as YYYY-MM-DD.
- `url`: the terms page, starting with https://.
- `yes`: the numbers of the points answered yes. It must hold 1, 2, 3, 6 and 7. Points 4 and 5 stay advisory.

The tool refuses a missing or malformed block, or a `yes` that lacks one of those points, with one line that names `terms_review`.

## Keep the real profile private
Write the real profile in the private wiki. Do not commit it here, and do not paste a provider name, host or address into a public page. Check it with the tool above before the first survey, and again after every edit.
