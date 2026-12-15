# Lesson: detect a request by its verdict, not by a header both verdicts share (#566)

route-prs counted any owner comment starting "Manager review" as a change request. But approvals start with the same header ("Manager review: good ..."), so every approval started a worker fix run with nothing to fix (worker flag on #550, PR 351). The header names who wrote the comment; only the verdict words ("Review: changes") or the hidden marker line `<!-- manager: changes -->` say what is asked. Before dropping the prefix, grep for everything that relied on it: route-act's auto review posted only that header, so it now adds the marker line, else auto reviews would silently stop starting fix runs.

Check: for each trigger phrase, write a test with an approval that uses the same opening words and expect "no change"; grep the repo for the old phrase before removing it.
