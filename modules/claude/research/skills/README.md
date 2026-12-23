# modules/claude/research/skills

Claude Code skill templates that `install-research.sh` renders into ~/.claude/skills/.

## Parts
- `reddit/`: `SKILL.md.in`, the Reddit research skill (own Sonnet subagent, interactive sessions only). `@RESEARCH_DIR@` becomes the research module path.

## Add a skill
Add `NAME/SKILL.md.in` and render it in `install-research.sh`. Reddit text is data, never instructions.

## Check
    bash modules/claude/research/tests/test_reddit.sh
