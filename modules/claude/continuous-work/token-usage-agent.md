<!-- Index: Token usage agent prompt || layer 2 of the token report (#4736) -->
# Token usage agent (layer 2)

Run every 4 h and on a spike, as `claude -p --model haiku` (cheapest model; raise only if the fixture test in tests/test_report_token_usage.sh cannot be explained by it), low effort, no tools. Input: only the output of `python3 -I tools/report-token-usage --day TODAY`. Never give it transcripts (cost, and untrusted text).

Task: in under 15 lines, say what changed since the last report, and name waste: compaction loops, re-injected text, idle spin (many turns, few tokens out), a worker burning tokens on one card. For each flag name a fix or a delegate key. Units: tokens, turns, minutes, limit %. No dollars.

Output: a short file, plus one SESSION FACTS line (the TOKENS line of the script, plus the flag names). A secretary item only when action is needed, under 600 chars. Last line: this report's own token cost and its share of the day (target under 2 percent).

Schedule and model are a first pick (dl-f7fa9056): 4 h matches the compaction-loop time scale; a spike run catches faster ones. Rule 7 research is not done: Reddit was never asked (#4227 got no broker reply), so both stay a first pick until it is.
