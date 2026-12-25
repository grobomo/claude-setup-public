# Lesson: a writer must emit the same kind string its rule file and its own filter look up (#2991)
Topics: master-log

The hub follower looked up rules for "hub." + type but wrote the bare type, so no hub.json rule ever matched a line. Check: write one line through the real writer, then run the rules Filter on it and assert the level.
