# Plan: one GitHub issue per sudo window
<!-- Index: one GitHub issue per sudo window || (old name; now "gsu run", see 0030) -->

Status: done 2026-12-14 (post-sudo-audits-to-github.sh and install script in modules/claude/gsu-run; audits post as issues). Audited 2026-12-16. Was: built 2026-12-07; waited on the user re-running the root installer. User request 2026-12-06:
"keep a record of all sudo commands ... each sudo window can be its
own github issue ... attach the audit report as a issue comment".

## Design
- Root side (claude-sudo-window.sh, audit): add "## Plan as granted"
  (the copy taken at grant) to the audit, and write it to the user's
  `~/.local/state/claude-setup/sudo-audits/<TS>.md` as well as
  `sudo-audit-latest.md` (one file per window: none can be missed).
- User side, new `post-sudo-audits-to-github.sh` (no root): for each
  audit without a `.posted` marker: issue titled
  `sudo window YYYY-MM-DD HH:MM: N cmds, OK|K unplanned`, label
  `sudo-window`, body = plan, closing comment = audit; marker keeps
  the issue URL. gh fails -> keep for the next run, log it.
- Trigger: systemd user path unit on the sudo-audits folder, plus a
  run at install (catches anything missed).
- Repo from an untracked config (`~/.config/claude-setup/sudo-window.env`,
  `REPO=OWNER/REPO`), never hard-coded (rule 8).
- The ALERT file stays: the issue is the record, the alert is the
  "look at this" flag. User deletes it.

## Steps
1. First window recorded by hand: issue #24 (done 2026-12-07 00:05).
2. Poster + tests with a fake `gh` (CI). Deliberate break.
3. Root audit change + test (CI, sudo-window job). User re-runs the
   installer (root-owned copy), which also installs the path unit.
