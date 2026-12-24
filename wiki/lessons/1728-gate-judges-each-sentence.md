# Lesson: the claim gate judges each sentence alone, so write one fact per sentence with its own entry (#1728)
Topics: board-and-github workers

`tools/claim-gate` checks a claim sentence by sentence. A sentence that states a fact needs its own Evidence entry; an entry cited for the paragraph does not cover a second fact in the same sentence. The board block prefix at the top of a comment counts as a claim too, so it needs an entry like any other sentence.

Rule: one fact per sentence, each followed by "(evidence N)". Keep the prefix factual, or make it carry an entry.

Check: pipe the draft through `tools/claim-gate route-done` before posting and reword every sentence it names.
