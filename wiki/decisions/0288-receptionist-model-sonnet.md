# 0288: receptionist model Haiku -> Sonnet (#4245)
<!-- Index: 0288 receptionist on Sonnet || one RECEPTION_MODEL constant for chat and link turns -->

Topics: wiki-and-docs
Status: accepted

## Context
The user asked (2026-12-29) for a better receptionist: items 8850-8853 showed wrong claims from the Haiku model. Decision 0281 sets a reply-time target.
## Options
1. Keep Haiku: cheap, fast, wrong claims.
2. Sonnet for the two answer turns (chat, link); summaries stay Haiku.
## Choice
Option 2: `RECEPTION_MODEL = "sonnet"` in serve-comms-app.py, used by the chat turn and the link turn. Card summaries and the quarantined link summarizer (decision 0033) stay on Haiku.
## Why and cost
Fewer wrong claims. Cost: more tokens per turn and somewhat slower replies. The 0281 reply-time target stays; re-measure after deploy.
