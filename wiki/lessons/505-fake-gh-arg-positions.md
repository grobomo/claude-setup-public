# Lesson: a fake CLI that reads `$N` breaks silently when the real call has a path in it (#505)

My fake `gh` built a URL from `$5`, then `$4`. Both were wrong: the call was `gh api -X PUT repos/p/q/contents/images/x.png`, so `$4` was the whole path, not the file name. The test failed with a body dump, which showed the real value at once.

Also: `agent_firewall.wrap` re-scans its text, so any link inside it shows `screen="SUSPECT: url"`. That is advisory only; the title is flagged from the earlier scan of the chat turns alone.

Check: print what the fake received (`echo "$@" >&2`) before writing the string cut from it; assert on the whole line, not a prefix.
