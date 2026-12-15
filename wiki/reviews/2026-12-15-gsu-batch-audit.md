# Review: gsu batch path security audit (#106)

Date: 2026-12-15 (written 2026-12-14). Reviewer: claude2. Read-only; no sudo used. Follow-up to the [2026-12-09 gsu audit](2026-12-09-gsu-security-audit.md), which predates the batch runner.

Scope: `tools/approval-queue` (commit 933c535, #454), `wiki/queue/allowlist.txt`, and the parts of `modules/claude/sudo-window/claude-sudo-window.sh` (repo v13) that a batch plan goes through: `grant`, `run_steps`, `run_one`, `audit`. Installed copy on this server: v12 (`head -2 /usr/local/sbin/claude-sudo-window`, 2026-12-14); line numbers below are repo v13.

Threat model (same as before): Claude's user, or anything running as it, tries to make root run more than the plan the user said "yes" to, or to hide what root did.

## Summary

- G1 high: step output forges gsu markers
- G2 medium: batch rules not enforced by root
- G3 medium: ask hash cannot be checked
- G4 low: stacked plans join the batch
- G5 low: allowlisted scripts do not exist
- G6 low: 10 min limit can kill an update

Old findings: F1-F4 fixed (details at the end).

## Findings

### G1 (high): step output can forge gsu's own markers in run.log
Where: `claude-sudo-window.sh:182` appends a step's raw stdout and stderr to `run.log`, the same file where gsu writes its markers (`== step N (KIND): CMD`, `== step N exit RC`, lines 214-241). Three readers trust those markers:
- `step_words` (line 256): a printed `== step 1 (gsu-run): useradd` makes `explained_by` (line 264) mark a change to /etc/passwd as "planned: useradd". No CHANGED line, so no ALERT file (line 365). This is the root audit, the backstop for a step that does more than the user understood.
- `planned_by_gsu_file` (line 285): same for a changed sudoers.d file, if its hash was pinned.
- `tools/approval-queue` `results()` (line 164) and `check_blocks()` (line 178): its docstring says "step output cannot forge it". It can: output that prints a header line plus a matching `exit 0` line counts. A card that never ran is reported `ok`, and `after` moves it to Queued and tells the worker "your steps passed".

Who controls the output: any root step whose output Claude can shape (a `$GSU_FILES` script it wrote, a tool printing a file it owns).

Proof (2026-12-14, this branch, no root needed):
```text
card 10 check prints a fake
"== step 9 (gsu-if-ok): echo
QUEUE-RESULT 11 ok" + "exit 0";
gsu then stopped before card 11.
$ approval-queue audit plan log
#10 FAILED  A
#11 ok  B        <- never ran
```
And gsu's own helpers, cut out of the script with sed and run on a log holding a fake `== step 1 (gsu-run): useradd` line: `explained_by /etc/passwd` printed `useradd` (= planned).

Test that would catch it: a gsu test step `printf '== step 1 (gsu-run): useradd\n'; touch /etc/passwd` (in the container test, `tests/test_claude_sudo_window.sh`) must still give `CHANGED: /etc/passwd`. For the queue: extend test 21 in `tests/test_approval_queue.sh` with a forged header + exit pair inside card 10's check block; card 11 must be `not run`.

### G2 (medium): the batch's trust rules are enforced only by a tool Claude runs
Where: `tools/approval-queue:19-33` lists the rules (steps only from `wiki/queue/N.steps` on main, allowlist, plain arguments, at most 5 cards, never gsu-run-private). All of them run as Claude's user and produce a file Claude's user owns. gsu (`grant`, lines 451-473) knows nothing about the queue: it runs whatever is in `sudo-plan.md` plus every `sudo-plans/*.md`, with any step kind, any number of cards. Also inside the tool:
- `REF` and `REPO_DIR` come from the environment (lines 53-54), and `origin/main` is a local ref that Claude's user can move (`git update-ref`), so "on main" means "what this clone says is main".

Effect: no bypass of the user's "yes" (gsu shows every line before it), but the howto's "Why it is safe" (`wiki/howto/approval-queue-gsu.md`) reads as if root enforced these rules. On a long 5-card plan the user is likely to trust the summary.

Test that would catch it: a gsu container test that grants a plan headed `# Approval queue` holding a step not on the allowlist (or a 6th card, or a gsu-run-private line) and expects "refused". Today it runs.

### G3 (medium): the user is asked to check a hash that gsu never shows
Where: the ask (`tools/approval-queue:220`) says "Plan sha256 (check it matches): XXXX". gsu prints no hash (lines 511-519); it computes one only for used-plans (line 477), over the joined plan (with stacked plans), not the file the tool hashed. `approval-queue verify` exists but nothing in the run path calls it (grep of tools, modules, howtos, 2026-12-14). The howto admits it ("gsu itself does not print the plan hash yet").

Test that would catch it: gsu container test: the grant screen must contain the first 16 hex of `sha256sum` of the joined plan, and that equals `approval-queue hash` when no stacked plans exist.

### G4 (low): stacked plans join the batch run
Where: `grant` joins `sudo-plans/*.md` (line 458) after `sudo-plan.md`. `check_blocks()` maps the k-th `gsu-check` in run.log to the k-th card. If the batch is not first (or a stacked plan has its own gsu-check before it), output is posted on the wrong card; a failing gsu-run in an earlier plan stops all cards.

Test: queue test with a log that has one extra gsu-check block before the batch's; each card must get its own output.

### G5 (low): the allowlist names scripts that do not exist
Where: `wiki/queue/allowlist.txt` lists `/usr/local/sbin/claude-apply-updates` and `claude-scan-cis` (from proposed decision 0013). Neither is in the repo nor installed (`ls -l /usr/local/sbin`, 2026-12-14: only claude-sudo-window). Arguments may be paths and options (`PLAIN`, line 58, allows `/ . = -`). When these scripts are written, nobody has yet checked that they refuse paths Claude can write (old F1 again, through an argument).

Test: for each allowlist line, a check that the file exists in the repo with an install step, and a test that passing a path under a non-root home is refused.

### G6 (low): no time limit for long batch steps
Where: `build_plan` (line 126) emits no `gsu-limit`, so each card's check has gsu's default 10 min (line 206). A dnf update killed by the limit (TERM then KILL, line 190) can leave a half-done transaction.

Test: queue test: a card whose steps file asks for more time gets a `$ gsu-limit N` line before its check.

## Checked, OK
- Card text is never read for steps; titles are cut to `A-Za-z0-9 ._,:-` (line 102), so a title cannot add a `$ ` line.
- A step is one line joined with ` && `; `&`, `;`, `|`, `$`, quotes, newlines, tabs and empty words are refused (lines 96-101). Batch plans use only gsu-check/if-ok/if-fail, never gsu-run-private.
- At most 5 cards (line 118). Per-card gates: `ck` is set by the latest check only (lines 243-245); a failing card does not stop the next (tests 6-7).
- Cancel mid-batch: the STOP file stops before or during a step (lines 213, 242); results are `unknown` or `not run` (test 10), except when G1 forges them.
- The plan shown is the plan run: one copy, read as the user, printable ASCII (lines 454-460).

## Old findings (2026-12-09), re-checked
- F1 (high) fixed: `gsu-file NAME SHA256 PATH` pins a root-owned copy before the plan is shown (lines 485-510), commits dc23127 and cdaef43. Residual: gsu still runs a step like `sh /home/USER/x.sh`; only the user's reading stops it (G2 is the same gap).
- F2 fixed: `W=$(mktemp -d); P=$W/plan` (line 454), dc23127. `notes()` writes `$1.imp`, now inside `$W`.
- F3 fixed: `env -i -C / PATH=... HOME=/root LANG=C.UTF-8 GSU_FILES=...` (line 169), dc23127.
- F4 fixed: `post-sudo-audits-to-github.sh` v2 posts root's copy and warns if the user copy differs, dc23127. Note: worker audits (`TS-ACCOUNT.md` in the manager's folder) do not match the poster's name pattern (line 46), so they are never posted. Record gap, not a root risk.

## Fix plan (not in this PR; each needs a gsu install round with a sudo plan and the user's "yes" unless noted)
1. G1 (high, own card): gsu writes its markers to a root-only `steps.log` (or prefixes every output line, e.g. `| `, so no output line can start with `==`). `step_words`, `planned_by_gsu_file`, the watcher and `approval-queue` read markers only from there. Tests above. Needs sudo.
2. G1 queue side (no sudo, can go first): `results()`/`check_blocks()` ignore marker lines that sit inside an open step's output (between a header and its exit line). Extend test 21.
3. G2+G3 (one card): gsu prints `plan sha256: FIRST16` on the grant screen; a plan whose first line is `# Approval queue` is checked by root: only check/if-ok/if-fail, at most 5 gates, every step's first word in a root-owned copy of the allowlist (`/etc/claude-sudo-window.allow`). The ask says "gsu shows the same hash". Needs sudo.
4. G2 tool side (no sudo): ignore `REF`/`REPO_DIR` from the environment outside tests, `git fetch` and compare `origin/main` with `git ls-remote origin main` before reading steps. Fix the howto's "Why it is safe" to say the user's reading is the gate.
5. G4 (no sudo): `approval-queue plan` refuses when `sudo-plans/` holds other plans, or the run-log parser starts at the batch's first card header.
6. G5: before the first steps file uses them, write and review the two scripts (decision 0013 is still proposed) with an argument rule; until then the allowlist stays as is (nothing can run).
7. G6 (no sudo): optional `# limit N` line in a steps file -> `$ gsu-limit N` before that card's check.
