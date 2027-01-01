# RCA 0173: a gsu run asked the user for a system value (#4732)
<!-- Index: RCA 0173 System value in a user prompt || write-deadman-config asked the user for a host and path -->
Topics: security workers

## Symptom
User, 2026-12-31 19:58 CST: did not know why a gsu run asked for "VPS target USER@HOST" and "Repo path on the VPS". Both are system facts, not secrets or logins. The run (#1970, built in #3791) held the user until they typed them.

## 5 whys
1. Why asked? write-deadman-config (#3791) read both values from the terminal.
2. Why a prompt? gsu steps run under env -i, so the values could not come from the environment; the quickest way to get them into a root-owned file was a paste.
3. Why was the VPS target the user's to give? Nothing said who owns it. No written rule named the sysadmin agent as the picker of the VPS.
4. Why did review miss it? The review checked secrets in files and the allowlist, not who is asked for what. The steps header even said "pasted inside the gsu run" and it read as normal.
5. Why did no lint catch it? No check looked for prompts in pinned scripts, and a plan had no plain summary of what the user types, so the odd ask was invisible in the plan.

## Fix (this PR)
- Decision 0337: the sysadmin agent picks the VPS and records it in /etc/claude-sysadmin-inventory; write-deadman-config reads it, no prompt.
- tools/check-gsu-steps-no-prompt: a prompt in a pinned script needs `gsu-prompt: secret` or `login`; a needs-input card needs 1-3 `# summary:` lines. Old cards are listed in wiki/queue/prompt-lint-baseline.txt until converted.
- The plan shows those lines as "Summary:" under each card.
- Tests: tests/test_gsu_steps_no_prompt.sh (fails on the old script), local test conf.
