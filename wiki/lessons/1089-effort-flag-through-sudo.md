# Lesson: set a worker's effort with the `--effort` flag in its command line, not an env var, and know the env var would beat it (#1089)

Worker runs start through sudo (tools/as-worker), which resets the environment (lesson 814), so `CLAUDE_CODE_EFFORT_LEVEL` set on the router never reaches the worker. A flag in the `bash -lc` command string does. Docs (code.claude.com/docs/en/model-config, "Adjust effort level"): the env var wins over `--effort`, which wins over `effortLevel` in settings; Opus 5.5 already defaults to `medium`, so only `low` lowers it. If a worker account ever sets the env var (shell profile, settings `env`), the flag is silently ignored.

Also: a value that goes into a shell string must come from a fixed list (EFFORTS in tools/route-start), never be passed through as typed.

Check: `bash tests/test_route_effort.sh` (E3: flag present; E5: junk text gives no flag and runs nothing). Live: `ps -o args= -C claude` on a worker run shows `--effort low` when ROUTE_EFFORT=low.
