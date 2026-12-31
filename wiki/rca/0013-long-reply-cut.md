# 0013: long replies cut or lost
<!-- Index: RCA 0013: long replies cut or lost || (#207) -->

Found: 2026-12-12, from #207 (a long reply sent
from the todo app did not arrive whole).

## Symptom
A long reply typed in the app failed with "bad
json", or reached GitHub cut short with no warning.

## Cause chain (5 whys)
1. Why "bad json"? The server read at most 20000
   bytes of a request and parsed only that part.
2. Why the silent cuts? Text was sliced at 9000,
   10000 or 20000 characters before posting, to
   stay under assumed limits; nothing told the user.
3. Why limits at all? gh got the body as one
   argument (`-f body=...`), and Linux limits one
   argument to 128 KiB (MAX_ARG_STRLEN).
4. Why never seen? Normal replies are short; no
   test sent one longer than a few hundred chars.

## Why tests missed it
No test posted text near any limit, or text with
multi-byte characters (up to 4 bytes per char).

## Fix
- gh() sends JSON bodies on stdin (`--input -`),
  so argument limits no longer apply.
- REPLY_MAX = 60000 chars (GitHub allows 65536;
  room for the sender tag and picture links).
- Longer text or an over-limit request: 413, the
  app says "too long" and keeps the text. Never a
  partial read, never a silent cut.
- Tests LR1-LR6; mutation test: putting a cut back
  fails LR1/LR3.

## Lesson
Never cut user text silently: refuse with a clear
message and keep the input. Test at the limits.

## Update 2026-12-31 (#4539): the router relay cut with a raw slice
clean() in tools/route-cards-to-workers ended with `res[:limit]`, so a
worker message on a PR or card was cut mid-word with no sign. Why it
stayed: the cap was a size guard written for links and mentions, and
no test fed clean() a message over the cap. Fix: cut_text() cuts at
the last line end, else sentence end, else space, and (limit 300 or
more) adds `[cut: N more chars; full text in the run log]` inside the
cap. A marked cut beats a bigger cap. Test: tests/test_route_clean_cut.sh.
