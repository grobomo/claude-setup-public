# Lesson: a comment needs "[L4 name]"; the bare "[L4]" of `board tag` is only for issue bodies (#1207)

All posts use one GitHub account, so the leading tag is the only marker that says "not the user". Readers (tools/secretary ours(), tools/board TAG_RX, comms-app is_claude) accept "[claude]", "[router]", "[L2]" and "[Ln name]", not a bare "[L4]". tools/deploy-main tagged its "Merged to main ... not applied" note with `board tag`, so the secretary handed it to the manager as a user item and the app showed it as the user speaking. Issue bodies are never run through those readers, so the bare tag is fine there (#414). Fix: the note uses "[L4 deploy-main]". tests/test_comment_tags.sh now fails any `gh issue comment` / `gh pr comment` call whose body does not start with a literal valid tag.

Check: `bash tests/test_comment_tags.sh`; before adding a new poster, give it its own "[Ln name]".
