# Lesson: grep a random token with `grep -F -e "$TOK"`, never `grep "$TOK"`: a token that starts with "-" becomes an option (#1173)

- What happened: test L23 in the comms-app login test failed about 1 run in 64. The session cookie is urlsafe base64, so sometimes it starts with "-"; `grep -c "$CK2"` then read it as options ("invalid matcher"), printed no count, and the check saw "1" instead of "10". L11 had the same bug hidden behind `!` (an error looks like "not found", so it passed for the wrong reason).
- Rule: any search for data you did not write (tokens, names, user text) uses `-F` (fixed string, no regex) and `-e` (or `--`) before it. Same for other tools that take options: put `--` before untrusted arguments.
- Check: feed the search a value starting with "-" in a test (L25) and mutate `-e` away; the test must fail.
- Also: a negated check (`! grep -q X`) passes on errors too; compare a count instead.
