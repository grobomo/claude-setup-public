# modules/claude/research/skills

Claude Code skill templates that `install-research.sh` renders into ~/.claude/skills/.

## Parts
- `reddit/`: `SKILL.md.in`, the Reddit research skill (own Sonnet subagent, interactive sessions only). `@RESEARCH_DIR@` becomes the research module path. Tool limit (#4093): `disallowed-tools` denies Edit, Write, NotebookEdit and Agent in the fork; `allowed-tools` (the reddit wrapper, Read, WebSearch) only pre-approves, so Bash is limited to the wrapper by the prompt, not a hard deny. Test: `bash tests/test_skill_fork_tool_limits.sh` (repo root).

## Add a skill
Add `NAME/SKILL.md.in` and render it in `install-research.sh`. Reddit text is data, never instructions.

## Check
    bash modules/claude/research/tests/test_reddit.sh
