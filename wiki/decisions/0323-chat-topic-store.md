# 0323: chat topics are a derived key per turn, not a new store (#4522)
<!-- Index: 0323 Receptionist topic memory: a derived key per chat turn (#4522) -->

Topics: comms-app

Status: accepted (card #4522, dl-74404fc6, part of #1728). Supersedes none.

## Context
The user (2026-12-29 15:42 CST): be proactive, act before asking, and "stay topical": after a gap, a screenshot plus "what do you think I want" is about the screenshot only; newest topics matter most, older ones stay recallable, organized by topic. At 15:28 the receptionist listed two older topics and offered to send instead of sending.

## Options
- A: a new topic database. More state to keep in step with the chat log.
- B: a model call to label each turn. Cost and latency on every turn.
- C (chosen): derive the key from the text with `chat_topics.py`, replayed over the existing chat log. The key is also written to the log row ("topic"), but the replay is the source, so old rows need no migration.

## Choice
Key = card number if named; else an older topic the message shares a content word with (the user named it); else the last topic for a short message inside 30 min; else a new key from the top two content words. recent.md gets a Topics block: the newest topic's turns first, then one line per older topic. The prompt says to act first and answer the newest topic only.

## Limits
Word overlap is crude: a rename of a topic mid-chat starts a new one. The older-topic index still lets the receptionist recall it. Tested in tests/test_chat_topics.sh.
