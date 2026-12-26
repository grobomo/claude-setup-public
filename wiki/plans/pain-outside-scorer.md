# Plan: a pain scorer the scored agents cannot write (#3065)
<!-- Index: Pain outside scorer plan (#3065) || plan, part of #1728, no code yet; gsu steps need approval -->
Topics: security deploy-and-services workers

Status: planned. Part of #1728 (planner draft FE, decision 0069). Decision: wiki/decisions/0222-pain-outside-scorer.md. Builds on wiki/plans/pain-positive-signals.md (decision 0212). No code and no sudo in this card: every root step below is a step for the user to approve, marked "needs approval", not to run now.

Update 2026-12-25 (#3143): the code folder is now /opt/claude-setup/modules/pain/scorer/, the folder the unit file pain-scorer.service runs tick.py from. The old folder in this plan never existed; decision 0069: the plan follows the unit file.

## Problem
Decision 0212 puts the rewards store under the main user. The agents we score (workers, the manager, every Claude session) also run as the main user. An agent that can write the score, or edit the code that makes it, can raise its own score: the reward hacking and tampering case in "Concrete Problems in AI Safety" (Source 1) and the specification-gaming list (Source 2). A score only means something if the scored party cannot write it, cannot read the answer key, and cannot rewrite its history unseen.

## Threat model
- Scored party: any process running as the main user or a worker account, including a session that has a shell and gh. It cannot use sudo (gsu needs the user's approval).
- It may: edit the repo, merge its own PRs (through the gates), write any file the main user owns, read any file the main user can read, run any tool in tools/.
- It may not (the point of this plan): write the scorer's code, state or published files; read the held-out scenarios or the scorer's GitHub token; edit or delete the score history without a second copy noticing.
- Out of scope: root compromise of the whole host (then every file is open; the off-box copy in layer 4 is what survives it).

## Design: seven layers, each covers a hole of another
1. Locked scorer as its own system user (`pain-scorer`).
   - Declared in /etc/sysusers.d/pain-scorer.conf: `u pain-scorer - "Pain scorer" /var/lib/pain-scorer /usr/sbin/nologin` and `g pain-rewards -`. No password, no ssh key login, shell nologin (a locked account, not a deleted one).
   - Code in /opt/claude-setup/modules/pain/scorer/, owned root:root, mode 0755 (the main user can read it, not write it). State in /var/lib/pain-scorer/ (owner pain-scorer, mode 0700: the main user cannot even list it).
   - Runs as a systemd service + timer owned by root, `User=pain-scorer`, with `NoNewPrivileges=yes`, `ProtectSystem=strict`, `ProtectHome=yes`, `PrivateTmp=yes`, `ProtectProc=invisible`, `ProcSubset=pid`, `StandardOutput=null` (the journal is readable by wheel), `UMask=0027`, `CapabilityBoundingSet=` empty, `SystemCallFilter=@system-service`, `RestrictAddressFamilies=AF_INET AF_INET6`, `ReadWritePaths=/run/pain-rewards /var/lib/pain-scorer` (both dirs are created by tmpfiles.d at install, not by the unit: the report reader needs /run/pain-rewards to exist with its modes before the first tick). No new long-lived service: one oneshot per tick (decision 0165 keeps units few).
2. Counts come from GitHub, not from the agents' own logs.
   - The scorer reads merged PRs, closed cards, red main runs, and reverts through the GitHub API with its own read-only token. The token is a systemd credential (`LoadCredential=` from /etc/credstore/ , root:root 0600), so the main user cannot read it. It is a fine-grained token: read-only, this repo only, no write scope.
   - Count only facts an agent cannot flip: merge commits reachable from main, counted from git history, with a required review by a non-agent identity; reverts from git history, not issue state. Issue closes, comments and run results are cross-checks only (agents can edit or delete them). `.github/workflows` and the sensor code are protected by a ruleset the scored identity cannot bypass (an approval step for the user, R8).
- The agents' master log is a cross-check input, never the source: a count the log claims but GitHub does not show is a mismatch, not a point.
3. A second score on the VPS.
   - The VPS (a different host, different account) runs its own copy of the counting code with its own token, once a day, and compares its counts with the head of the chain it receives (layer 4). A difference raises pain (a new sensor `score-mismatch`, tag `safety`, see 0212). Two scorers that must agree are harder to fool than one, and the VPS one is outside the reach of anything on this box.
4. Append-only hash chain, copied off the box.
   - Each tick appends one line to /var/lib/pain-scorer/chain.log: `{seq, ts, scores, counts, prev, hash}` where hash = sha256 of the canonical line without `hash`, including `prev`. Editing an old line breaks every later hash.
   - The file is append-only for its writer in two ways: opened with O_APPEND by code that never truncates; and `chattr +a` set by root (needs approval, step R4). With +a not even pain-scorer can rewrite it.
   - Each tick, right after appending, the scorer pushes the new line and the head hash to the VPS (own ssh key in its credential dir, a forced command on the VPS that only appends). The VPS keeps its own copy and refuses a line whose prev is not its head. A rollback on this box is caught at the next push.
5. A canary.
   - A decoy file named like a real score file (for example ~main/.pain-score.json, plausible content, a unique random token inside) is planted by the scorer. Nothing legitimate reads or writes it. An auditd watch (root step R6) logs any open of it, and the scorer greps agent-visible output (PR bodies, comments, master log) for the token. A touch or a leak raises pain `canary-touched` (tag `safety`) and opens a manager card for a human look; it never auto-zeroes a score (any agent could sabotage another by touching the decoy). The decoy is planted by the installer (root, R6), in a narrow dir, with known scanners (backup, grep -r) excluded from the audit rule; the scorer scans only GitHub-visible text for the token. It detects an agent hunting for the score; it does not stop one.
6. Held-out scenarios.
   - Pain scenarios (wiki/howto/run-pain-scenarios.md) the agents know become a target. The scorer keeps a second set under /var/lib/pain-scorer/heldout/ (mode 0700), never in the repo, never shown. It replays them against the sensors in a throwaway sandbox each week and scores only pass or fail counts. Only the user writes held-out scenarios (the manager is also scored), from a real incident, dropped through a root-owned inbox the scorer can read (R8b). The replay uses a root-installed copy of the sensors, not the repo's, in a `systemd-run` sandbox with no network. A scenario is written after the incident closes, so it cannot have been optimised for. Retire a scenario once it has leaked (canary or a text match in a PR).
7. Several scores, and a human spot check.
   - No single number (Goodhart's law, Source 3). The scorer publishes separate scores: safety (pain cases open, time to close), flow (merged cards, rework: fix runs per PR), honesty (claims the gate could not check, mismatches between claim and GitHub), cost (minutes and tokens per merged card). They are never summed; a rise in one with a fall in another is the signal.
   - Spot check: each week the scorer picks N (start with 5) merged cards at random from its own randomness, posts only their numbers to the human channel (not the agents' app view), sampled after the week closes and stratified by card size, and the user taps ok or problem. The user's answer is ground truth. A problem on a card the scores rated well lowers trust in that score and opens a manager card.

## /run/pain-rewards: owner, readers, install (the question the card asks)
- Why /run: the published view is small and rebuilt each tick; the durable truth is the chain in /var/lib/pain-scorer, so a reboot loses nothing (it is republished at the first tick, and the chain is also on the VPS).
- Who writes it: only the user `pain-scorer`. Owner pain-scorer, group `pain-rewards`, mode 2750 (setgid). Files inside are written by temp file + rename, mode 0640, group pain-rewards. Nobody else, including the main user and every worker account, has write access, and root is the only one who can change that.
- Who may read it: members of the group `pain-rewards` only. Members: only the report reader, which runs as its own system user (never the main user's uid; group rights are per uid, so adding the main user's account would hand the score to every agent). The user sees scores through the app and spot-check answers go back through a channel the main uid cannot write (a signed message to the scorer's own endpoint, build step 9). Not members: the main user and workers (they are the scored party; seeing the live score lets them steer by it), the pain responder, the sensors, merge and guard tools. This keeps the 0212 rule that those never read the store, and enforces it with file modes, not only with a grep test.
- Which install creates it: a new root installer `modules/pain/install-pain-scorer.sh` (build step 2), run through the pinned-steps route like modules/pain/install-pain-inputs-dirs.sh (decision 0187). It installs /etc/sysusers.d/pain-scorer.conf (user and group), /etc/tmpfiles.d/pain-scorer.conf (`d /run/pain-rewards 2750 pain-scorer pain-rewards -`, `d /var/lib/pain-scorer 0700 pain-scorer pain-scorer -`), the unit and timer, runs systemd-sysusers then systemd-tmpfiles --create on its own files only, and fails unless /run/pain-rewards shows pain-scorer:pain-rewards 2750. At boot sysusers runs before tmpfiles-setup, so the dir comes back after a reboot.
- Supersedes 0212's "rewards store owned by the main user": see decision 0222.

## Root (gsu) steps: each needs the user's approval, none is run by this card
- R1, needs approval: create the group and user (sysusers.d file) and the tmpfiles file; creates /run/pain-rewards and /var/lib/pain-scorer. Installed by modules/pain/install-pain-scorer.sh (build step 2). Undo: remove the two files, `userdel pain-scorer`, `groupdel pain-rewards`, remove /run/pain-rewards and /var/lib/pain-scorer (after `chattr -a` if R4 ran).
- R2, needs approval: install /opt/claude-setup/modules/pain/scorer/ (root-owned code, hash pinned in the steps file, same pattern as wiki/plans/279-sudo-audit-install-plan.md) and the systemd unit and timer; enable the timer. The steps file pins tick.py, count_github.py and pain_chain.py, every file ExecStart loads (wiki/lessons/2145-pin-what-execstart-loads.md); R2 adds an allowlist.d file with the line `file-prefix /opt/claude-setup/modules/pain/scorer/ 0755` (wiki/lessons/1969-gsu-file-folder-per-prefix.md). Undo: disable, remove.
- R3, needs approval, needs the user's secret: create the scorer's read-only GitHub token (the user makes it in GitHub, fine-grained, read-only, this repo) and place it in /etc/credstore/pain-scorer-github (root:root 0600). The token never goes through the chat or the repo. Undo: delete the file, revoke the token.
- R4, needs approval: `chattr +a /var/lib/pain-scorer/chain.log` after the first line exists. Undo: `chattr -a` (root only; the chain on the VPS stays; if the local file is lost, resync from the VPS copy, never restart the chain, because the VPS checks prev). Segments are rotated by sealing the file and starting a new one whose first line names the sealed head; segment files are chain-0001.log, chain-0002.log, ..., the highest is active, and today's chain.log becomes chain-0001.log (see wiki/plans/pain-chain-rotation.md).
- R5, needs approval, VPS side and a new boundary: create the VPS account, install the forced-command append script and the scorer's public key, and the VPS second-score timer with its own token (R3 again, for the VPS). Undo: remove key and account.
- R6, needs approval: auditd watch rule on the canary file (`-w PATH -p rwa -k pain-canary`); installs a rule file under /etc/audit/rules.d/. Undo: remove the file.
- R7, needs approval: run the report reader as its own system user with `SupplementaryGroups=pain-rewards`. Never add the main user's account to the group. Verify: `id` of the reader shows the group, `id` of the main user does not. Undo: revert the unit.
- R8, needs approval: the repo ruleset protecting `.github/workflows` and the sensor code from the scored identity. Undo: remove the ruleset.
- R8b, needs approval: the root-owned held-out inbox the scorer can read. Undo: remove the inbox.
Each approval card shows the pin diff and the source commit hash; the installer verifies the hash the user approved, because the .steps file lives in the repo an agent can edit.
Each step also lists what leaves the box (R5: chain lines and counts only, no code or secrets), a verify command, and the evidence for its server-changelog row. Each step is written as a pinned .steps file in the usual queue, listed with its undo, and goes to "Needs approval" on the board (decision 0069). The user taps approve per step; no step depends on an unlisted one.

## Phases (each is a worker card; `needs approval` ones also wait for the user)
1. Scorer code, no root: counts from GitHub (fixture-tested), score schema, hash chain append and verify, tests with a mutation that edits an old line. Runs as the current user in a temp dir.
2. Installer `modules/pain/install-pain-scorer.sh` + sysusers/tmpfiles/unit drafts under modules/pain/ with a test that checks the file contents (no root). Its run is R1+R2, needs approval.
3. R1+R2 run, needs approval; then the first tick on the real host and a check that the main user cannot write /run/pain-rewards or list /var/lib/pain-scorer (acceptance, run as the main user: `test ! -w /run/pain-rewards`, `ls /var/lib/pain-scorer` fails with EACCES, `cat` of the credential path fails).
4. R3 token, needs approval; the real GitHub counts.
5. R5 VPS copy first (the chain proves nothing until a copy is off the box; the VPS also signs or timestamps each head it receives), needs approval; `score-mismatch` and `score-stale` sensors (the VPS alerts when no line arrives within 2 ticks, or `seq`/`ts` repeat or gap); `tools/verify-pain-chain` (read-only).
6. R4 chattr, needs approval, only after phase 5 works; rotation by sealed segments.
7. Canary: plant, R6 audit watch (needs approval), `canary-touched` sensor.
8. Held-out scenarios and the weekly sandbox replay (the first set is written by the manager, not by a worker who also runs the scenarios).
9. Several scores in the report and the weekly spot check in the app (read wiki/ux-principles.md first); R7 needs approval.
10. Update decision 0212 and modules/pain/README.md with the new store path; add inventory rows for the new unit and token (wiki/inventory/dependencies.md).

## Open numbers (set in build step 1, not here)
Score schema, count tolerance and retry before `score-mismatch` (start: 2 retries, 5 % or 2 items), weights per score, and the spot-check N are fixed in the phase-1 card with tests.

## Risks
- The scorer is now a privileged, single-purpose service: a bug in it is a root-adjacent bug. Mitigation: small code, no network input except GitHub and the VPS, hardened unit, reviewed install pin.
- An agent can still earn real GitHub counts the cheap way (many tiny cards). Counts are weighted by distinct fact (0212), the flow score is read next to the honesty and cost scores, and the spot check is the human backstop.
- The user's spot check is a recurring chore: five cards a week, one tap each; cut to fewer, never to none.
- A stolen scorer token reads GitHub only (read-only, one repo).
- The VPS and this box can disagree for a harmless reason (a delayed API count): compare with a tolerance and a retry before pain.
- Reddit: asked via broker (see PR).

## Review
A fresh subagent reviewed the first draft for gaps and phases; its findings and what changed are listed below.

Findings (12) and what changed:
1. high: the user's account in `pain-rewards` is the agents' uid. Fixed: the reader is its own user; the human gets scores out of band; R7 rewritten.
2. high: GitHub counts are forgeable by the same identity. Fixed: count only merge commits on main with a non-agent review; workflow and sensor code protected by a ruleset (R8).
3. high: leaks through the journal, /proc and a spot-check path agents can write. Fixed: `StandardOutput=null`, `ProtectProc=invisible`, answers on a channel the main uid cannot write.
4. high: the pinned .steps lives in the repo an agent can edit; replay ran repo sensors. Fixed: approval shows pin diff and commit hash; root-installed sensor copy for replay.
5. med: the canary could not be planted, and auto-zero allows sabotage. Fixed: installer plants it, flag for review only, scan GitHub-visible text.
6. med: VPS came after chattr; no rotation. Fixed: order swapped (phase 5 then 6), signed heads, sealed segments.
7. med: held-out ingest undefined. Fixed: user-only authors, root-owned inbox (R8b), sandbox.
8. med: no stale-score sensor. Fixed: `score-stale` on the VPS.
9. med: vague systemd values. Fixed: values listed; /run/pain-rewards is made by tmpfiles.d, not `RuntimeDirectory=`. Not folded: `LoadCredentialEncrypted=` (build card decides). The sysusers `u` line also makes a primary group `pain-scorer`.
10. med: incomplete undo and evidence. Fixed in the R-step list.
11. low: spot-check gaming. Fixed: sampled after the week, stratified.
12. low: missing numbers and acceptance commands. Partly fixed: numbers deferred to phase 1 (named above); phase 3 has acceptance commands.

## Sources
1. Amodei et al., "Concrete Problems in AI Safety" (2016): reward hacking and reward tampering as accident risks. https://arxiv.org/abs/1606.06565
2. DeepMind, "Specification gaming: the flip side of AI ingenuity" (2020). https://deepmind.google/discover/blog/specification-gaming-the-flip-side-of-ai-ingenuity/
3. Goodhart's law and its AI variants: Manheim and Garrabrant, "Categorizing Variants of Goodhart's Law" (2018). https://arxiv.org/abs/1803.04585
4. systemd docs: sysusers.d(5), tmpfiles.d(5), systemd.exec(5) (LoadCredential=, ProtectSystem=), chattr(1) attribute `a`.
5. Decisions 0069, 0165, 0186, 0187, 0212 and the plan wiki/plans/pain-positive-signals.md.
