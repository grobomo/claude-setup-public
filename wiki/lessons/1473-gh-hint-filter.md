# Lesson: gh has no switch for its "event listen" hint, so filter stderr in the shim (#1473)
Topics: shell-and-scripts workers
<!-- Index: gh shim hint filter (#1473) || gh event listen hint dropped from stderr -->

`gh help environment` (gh 2.106) lists no variable to turn off the multi-line "hint: ... gh event listen ..." block that gh prints on stderr, so the gh shim (tools/gh-shim/gh) now drops it.

- Drop only a "hint:" block (the line plus indented or "hint:" follow-up lines) that mentions "gh event listen"; write every other stderr byte unchanged.
- Hold a partial line across read chunks and flush it at EOF, or a split hint leaks and a final line is lost.
- The shim must pipe stderr to filter, so it no longer execs gh directly except for a stacked second copy (GH_SHIM_ACTIVE). GH_SHIM_NO_FILTER=1 restores the plain exec.
- A repo scan found no tool that parses gh stderr merged with stdout; the shim covers the rest.
- Tests: tests/test_gh_shim_hint.sh (mutations: ignore the needle, skip the final flush, drop the partial line: each fails a test).
