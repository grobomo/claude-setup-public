# Lesson: find a JSON block by its opening fence and json raw_decode, not a non-greedy regex to the closing fence (#2393)
Topics: router testing

A non-greedy regex like ```json(.*?)``` stops at the first three backticks, even inside a JSON string (a card body with a code block), so the split of #1728 got JSONDecodeError. `json.JSONDecoder().raw_decode(text)` parses one value and ignores what follows, so the closing fence is never needed. Source: #2393, #1728.
