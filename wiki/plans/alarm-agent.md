# Plan: an agent resolves alarms; the manager reviews later (#1172)
<!-- Index: Alarm agent (#1172) || draft; L2 files alarm cards for L3, L4 reviews later -->

Status: draft 2026-12-17, rewritten after a fresh-subagent review (14 fixes, all adopted). Manager card #1172. Builds on [alarm-resolution](alarm-resolution.md) (escalation, urgent tier) and the [alarm runbook](../howto/alarm-runbook.md). Lands after PR #904 (runbook).

## Ask (user, #1172, 2026-12-17)

"Too much work on your plate. Build an agent that resolves alarms and just notifies you of the fix later. L2 gathers alarm info and searches the wiki for helpful lessons or related info, and creates a card for an L3 worker to fix; L4 reviews later without blocking, but can re-assign the card back to L3 if L4 disagrees." Later: "L3 workers should verify L2's findings in all cases; L3 is responsible for mistakes, not L2. L2 should still be corrected when mistakes are found."

Levels ([glossary](../glossary.md)): L2 = Sonnet support agent, L3 = workers, L4 = manager.

## Research (rule 7)

- Ticket, then validator, then PR: a triage agent writes a plan and opens a ticket; an implementation agent opens a PR linked to it ([LaunchDarkly](https://launchdarkly.com/blog/building-a-self-driving-ops-triage-loop/)). Same shape as here.
- Check the outcome, not whether the fix ran; flag for a human when the alarm comes back ([Dynatrace](https://www.dynatrace.com/news/blog/closed-loop-remediation-auto-remediation-best-practices/), [dev.to](https://dev.to/linchuang/auto-remediation-what-if-your-monitoring-system-could-fix-things-cdj)).
- Risk tiers: routine fixes run alone, risky ones need approval ([The New Stack](https://thenewstack.io/a-simple-safe-path-for-automating-remediation/)).
- Runbook as the contract between people and the agent ([Amazon paper](https://cdn.amazon.science/78/ae/133af2444c9f98d4dd40d025751f/scipub-approval152129-40856700-humanintheloop-runbook-improvement-with-agentic-support-automation.pdf)).
- GitHub: `Pritom14/runbookai`, `acarmonag/ai-runbook-automation` let the model run diagnosis tools itself. Not used: our L2 has no tools by design (quarantine); the wrapper gathers the facts.
- Reddit r/devops (community opinion, quarantined summary): automate only fixes whose end state never changes; restarts loop when the cause persists; every automated change goes through review plus a validation report; page a person when the alarm does not clear ([thread](https://reddit.com/r/devops/comments/1v9i52j/automated_remediation_through_runbooks_in_prod/)).

## Design

0. First (in this PR): CODEOWNERS covers `modules/claude/office-watchdog/`, `tools/worker-alarm`, `modules/agent-firewall/`, `tools/board` (the new alarm-agent dir is added when card B creates it). A worker PR touching them needs the manager's OK (protected gate).
1. Inbox, not action. The watchdog (no LLM) only appends `{key, first, msg}` to `STATE_DIR/alarm-inbox.jsonl` when an allowlisted key reaches streak `WATCHDOG_AGENT_RUNS` (default 6, 30 min). Once per key; streak 7-47 adds nothing. Its contract (check and log) stays.
2. Allowlist in code ("agent: yes"): STUCK PR, CRASHED, HUNG, LONG, START FAILS. Everything else stays with L4: manager:*, relay:*, watchdog:*, STOP-ALL, remote down, deploy:*, PR CAP, OLD PR, ROUTER *, ALL IDLE, NO CARDS, NOT LOGGED IN, EXAM FAILED. The code list is the source of truth; the runbook column mirrors it (a test compares them).
3. Key normalizing: strip "for N min", "running N min", "after N fix runs" ([worker-alarm](../../tools/worker-alarm) :366, :369; check-office.py :242) so a changing count keeps one key. Tests.
4. Alarm-agent timer (new unit, separate from the watchdog) reads the inbox. It does nothing when: STOP-ALL; `tools/usage-pace` not ok or `usage-pause-until` set; any L4-only key or manager:down active (hold, retry next run). Dedup by key family and cause.
5. Self-reference: if the card already has label `alarm`, or the stuck worker would get its own fix, the key goes to L4.
6. Mechanical fix (no LLM), STUCK PR only: rerun the failing job when the same job name with the same first error line failed on another PR in 24 h (flake rule). One rerun per PR per head, logged. No update-branch.
7. L2 triage: `run_model` of `triage-issue-with-l1` (Sonnet, `--tools ""`, empty cwd, `--strict-mcp-config`). Input: key, its runbook row, wiki matches (the wrapper greps `wiki/lessons/`, `wiki/decisions/` and `wiki/howto/` for the key family's words; top 5 file names plus matching lines; L2 has no tools), its last 10 corrections (step 13), facts the wrapper gathers (route log tail, failing check tail), each scrubbed with `scrub()`/`SECRET` from check-security-drift.py plus the `tools/scan-for-private-data.py` patterns. Never raw worker transcripts. Output JSON `{cause, title, plan, files}`, length-capped, `fw.scan`ned. L2 writes `#N`, never URLs. Refused to L4 if it names a protected path, sudo, gsu or deploy.
8. Card: filed P1, Queued, labels `worker-ok` and `alarm`. Body: a fixed template "Plan: fix alarm KEY. The brief below is L2's guess: check every finding against the logs and code first; you own the fix and its mistakes. End with a comment `L2 check: right` or `L2 check: wrong: WHY`." plus `<!-- alarm-key: KEY -->`; L2's text goes in a separate comment "[L2 dispatch] Brief:" wrapped by `fw.wrap`. One open card per key (a repeat adds a comment); cap 3 new cards a day, past it the key goes to L4.
9. While a handoff is open, the watchdog holds its ladder item and comments for that key. Needs alarm-resolution card A first.
10. L3 fixes it like any card. Green, unprotected PRs merge without L4 (decision 0091); protected paths wait for the manager's OK.
11. Outcome check per key family, for the 24 h after the fix's deploy, counting only normal watchdog runs (not STOP-ALL, ROUTER OFF or high usage). Key not seen: QA note "alarm gone". Seen: new facts on the card, label `manager`. Too few normal runs: "unknown", to L4.
12. L4 review, not blocking: one digest item a day, "alarm fixes to review": card, PR, cause, outcome. To disagree: `board send-back N -F FILE` files a follow-up card "redo #N" (worker-ok, reason in the body, no manager label) instead of reopening. Never a hand move.

13. L2 corrections. The alarm-agent timer reads the `L2 check: wrong: WHY` comments on closed alarm cards (and L4 send-back reasons) into `STATE_DIR/alarm-agent/corrections.jsonl` (scrubbed, capped 300 chars each). The last 10 go into L2's prompt, wrapped by `fw.wrap` as data. A card closed with no `L2 check:` line gets a digest note (L3 skipped the check).

## Tests

- Streak 5 -> no inbox line; 6 -> one; 7-47 -> no more.
- L4-only key, self-referential key, protected path in L2 output -> L4 item, no card.
- STOP-ALL or pace not ok -> nothing happens.
- Keys with different counts -> one normalized key.
- Same key twice -> one card plus one comment; 4th card in a day -> L4 item.
- Flake match -> one rerun per head, no card; no match -> card.
- Fake L2 output with a secret -> not filed, L4 item.
- Outcome: gone -> "alarm gone"; back -> manager label; few normal runs -> unknown.
- `board send-back`: files "redo #N"; the router gives it to L3 (path in route-cards-to-workers :77-87, :3022-3034).
- Runbook column matches the code allowlist.
- Wiki search: a key family finds a known lesson file; no match -> empty section.
- `L2 check: wrong: X` on a closed card -> one corrections line, in the next prompt; no check line -> digest note.
- Fake gh, SECRETARY_CMD and model in tests; no real cards.

## Phases

1. Card A (worker-ok): steps 1-3 and 9 (inbox, allowlist, key normalizing, ladder hold). After alarm-resolution card A. (built: #1179)
2. Card B (worker-ok): steps 4-8 (timer, gates, flake rerun, L2 with wiki search, card template that makes L3 check the brief, filing). Ships with filing off (dry run: log only) until phase 3 merges. (built: #1180)
3. Card C (worker-ok): steps 11-13 (outcome check, digest, `board send-back`, L2 corrections); then turn filing on.

Step 0 and the runbook column are mine (#1172).
