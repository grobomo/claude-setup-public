# Lesson: an all-words search needs key words, not the whole question (#4868)
Topics: comms-app

chat_memory.search (#4259) keeps a turn only if it holds every query word. Passing the user's whole question ("do you remember the zebrafish plan?") finds nothing, because no saved turn contains all of "do", "you", "remember". The receptionist path therefore searches each key word (4+ letters, minus a stop list) and merges the hits, newest first. The app box passes the user's own words unchanged, where all-words is what they expect.

Check: tests/test_chat_memory_wiring.sh ("key words skip stop words", "rotated chat quoted in recent.md").
