# Lesson: when a CLI has no off switch for stderr noise, filter in the one shared wrapper (#1473)
Topics: shell-and-scripts board-and-github

`gh help environment` (gh 2.106.0) has no setting for the "gh event listen" hint. No tool merges gh stderr into parsed output (all use separate pipes), so nothing mis-parsed today. The shim `tools/gh-shim/gh` is the one place every call passes, so it drops the "hint:" block there. `GH_HINT_FILTER=0` restores plain exec.
