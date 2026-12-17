# Lesson: a missing image library is not a blocker, and journal names must be sorted by parsed key (#1051)

The server has no Pillow or ImageMagick, but the card needed screenshots shrunk to 800 px. A PNG is a few chunks plus zlib, so about 80 lines of stdlib (unfilter, box average, write) did it, and the test builds PNGs with all four filter types so the decoder is proven, not assumed. Own your small dependency before adding one (rule 6).

Second trap: journal files get `-1`, `-2` suffixes when two land in the same second, and a plain `sorted()` puts `X-1.json` before `X.json` (`-` sorts before `.`). The test helper first failed on exactly this; sort by (stamp, number) as the runner does (lesson 986).

Third: when a test fake's error mode becomes meaningful (a cap subtype now exits 0), make the fake take the subtype as a value, so old and new cases share one fake.

Check: `sh modules/claude/role-agents/tests/test_run_ux_walker_agent.sh` has the filter and ordering cases.
