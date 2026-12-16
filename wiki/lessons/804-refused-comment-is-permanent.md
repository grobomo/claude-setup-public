# Lesson: a guard refusal is permanent for that text, so do not retry it every run (#804)

The health check posted a P1 comment on the card each minute. The comment guard refused the text because an open ask was on the card. The check treated the refusal like a temporary error and tried again every run, so the same refusal filled the log once a minute. The same text meets the same guard every time, so a retry cannot succeed until the card changes.

The fix logs the refusal once and remembers it, and posts again only when the text or the card state changes. A real transient error (network, rate limit) still retries.

Check: when code calls a guard that can say no, tell a refusal (permanent for this input) from a failure (may pass later). Only the failure gets a retry. A test should run twice on the same input and count the attempts.
