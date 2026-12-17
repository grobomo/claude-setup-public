## Subagent models (#246)
Pick the cheapest model that does the job.
- Read or summarize a web page, Reddit: Haiku (web-fetch).
- Grep or read many files, logs: Haiku (`scan-files` agent).
- Multi-step research, code search: Sonnet (general-purpose).
- Mechanical judges: Haiku (`claude -p`).
- Code, plans, decisions, security review, anything shipped: main model, no subagent.
- Never use Explore: it runs on Opus here.
