# Lesson: a new router state needs every reader taught

**Lesson:** when the router gains a worker state, grep each reader of the
heartbeat (alarm, app idle reasons, wake text) and add the word to each,
with one test per reader and a mutant that drops the mapping. Unknown states
fall through silently ("not busy" = idle in the alarm).
