# modules/claude/research

Research tools for Claude.

- `reddit`: polite wrapper around reddit-reader (decision 0007).
  Caches results, waits 10 s between live calls, stops for good on the
  first block or rate limit (delete the BLOCKED file to resume, a
  human decision). Interactive sessions only.
- `install-research.sh`: `[install|undo]`; installs the Claude Code skills
  `reddit` and `research` (~/.claude/skills/NAME/SKILL.md) pointing at this folder.
  The reader (pinned commit + venv in ~/projects/reddit-reader) is set
  up separately: wiki/plans/setup-script.md.
- `research-gate`: #5051 self-check gate for the research agent's summary file (`research-gate FILE`, or `--keep SLUG` to save stdin then check). Plan: wiki/plans/research-agent.md.
- `skills/`: skill templates that `install-research.sh` renders.
- `tests/`: `test_reddit.sh` and `test_web.sh` (see Tests below).
- `web`: `web get URL` / `web status`, a polite web reader (plan:
  wiki/plans/polite-web-reader.md). Obeys robots.txt, one request per
  host every max(Crawl-delay, 5 s), caches pages 24 h, stops for good
  on 403/429/503 for that host. Python standard library only.

`tools/reddit` is a small wrapper so the old path keeps working.

## Tests
    bash tests/test_reddit.sh
    bash tests/test_web.sh
    bash tests/test_research_gate.sh

test_web.sh uses local test servers, no internet.
Fake HOME with a fake reader: live call, cache hit, block -> stop,
refusal after block, status, skill installer. No network.
