# Lesson: when a card's source is on a repo the worker cannot read, build from the public parts that carry the same facts and say so in the file (#3355)
Topics: workers

The card asked for steps "in digest order" from a digest posted on the board repo; worker tokens get 404 there. Instead of guessing the digest, the playbook takes its steps from the planner brief, the feed sources and the master plan, and a "Source note" in the file says so, so a later card can reorder it.
