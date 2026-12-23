# Lesson: a path rule in a regex needs an end boundary and a docs exception, or it both misses the bare folder and catches READMEs (#2405)
Topics: workers testing

- Context: the router held a card off small hosts because its body named the comms-app module README; the rule matched any path in the comms-app module folder, but not the bare folder name (it needed the trailing slash).
- Fix: a negative lookahead drops paths ending in .md, and `(?![\w-])` lets the bare folder match without matching longer names.
- Check: test the bare name, a docs path, two code paths, and a docs path followed by a code path on one line.
