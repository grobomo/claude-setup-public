# Lesson: to find a branch by a name part across all prefixes, newest first, use one GraphQL refs query, not REST matching-refs (#1782)
Topics: github router

REST `git/matching-refs/heads/X` only matches a prefix, so "any worker's branch for card N" (`*/N-*`) would need one call per worker or a full ref list. GraphQL `refs(refPrefix:"refs/heads/", query:"/N-", orderBy:{field:TAG_COMMIT_DATE, direction:DESC})` does a substring match and sorts by commit date in one call. Still check each returned name with a strict regex: the query is a substring filter, and the names are outside text.
