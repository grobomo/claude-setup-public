# Lesson: a value that leaves the host (a node name on GitHub) needs the same strict rule at every script that reads it, plus one test that feeds each script the same bad set (#2849)
Topics: deadman testing

The pod scripts each had their own name check (32 chars, dots allowed in the GitHub checker), so a host name could reach a public issue through the loosest one. The fix copies one short regex into each script and tests all of them with one list of bad names (dotted, IP, upper case, 17 chars); a mutation that loosens any one is caught.
