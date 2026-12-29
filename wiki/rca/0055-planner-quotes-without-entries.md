# 0055: planner posts were refused because their file quotes had no Evidence entry of their own
<!-- Index: RCA 0055: planner quotes without entries || 15 of 73 planner ticks in 24 h were refused, 11 for "no evidence entry"; the draft quotes path:line but cites only its own tick file (part of #1728) -->

Found: 2026-12-29, manager, from a LOW-SUPPLY alarm (secretary item 8797: "0 startable cards for 2 free workers"). Part of #1728.

## Symptom
During the P0 (#1728) workers start only planner cards. In the 24 h to 13:18 CST on 2026-12-29 the planner ran 73 ticks: 37 posted, 15 refused, 12 post-timeout, 8 error, 1 pii (planner-ticks.jsonl). Post-timeout and draft timeouts are RCA 0053. The 15 refused ticks threw away 16766 s (4.7 h) of draft time. 11 of the 15 reasons are "no evidence entry"; 3 are "evidence says no" or "unclear"; 1 is "26 claims, the limit is 15".

The 13:07 tick shows the pattern: it was refused for "no evidence entry: "A key once dropped by one of these three name checks gets"", and that text is the whole of modules/runner/collect-planner-feeds line 68 on main. A true quote was refused.

## Cause chain
1. Why "no evidence entry"? check-claims asks a model to pair each claim with an entry. Since #4084 an "(evidence N)" tag fixes the pair in code; with no tag the model's pick is used, and no pick means "no evidence entry" (tools/check-claims, check()).
2. Why no tag and no pick? The brief tells the drafter to write each fact as "tools/x:12 says: ..." (modules/runner/planner-brief.md:58-59). But evidence_part() in modules/runner/start-planner-run writes one entry, the kept tick file, and adds a second entry only for the How-to-read line (#3672). The "path:line" a draft quotes never becomes an entry and gets no tag.
3. Why does the model sometimes pass it? The one entry, the kept tick file, holds the draft itself and the feed, so the quote is in it. Whether the model pairs a file-line quote with that file is its own call; 37 ticks posted, 11 did not (my reading: the same draft form passes or fails by the model's pick).
4. Why does one refusal cost the whole tick? The revise call and the drop-one-card path (#3395, #3453) work from the gate's reasons; a quote that fails on both rounds ends the tick as "refused", and the draft of 400-1100 s is lost.

## Why nothing caught it
- Lesson 3672 found the fix for one fixed line (How-to-read: quote the source line, tag it, add path:line as an entry) but it was not applied to the drafted items, which use the same "path:line says:" form.
- RCA 0046 made the tag decide the entry, but only where a tag exists; a post with no tags still falls back to the model's pick.
- The planner tests post through a fake gate, so the model's pick is never part of a test.
- The refused share has no alarm of its own (RCA 0053 adds a yield alarm, delegated).

## Research
- SymGen (MIT): the model's citations point to the exact place in the source, so a check follows the pointer instead of judging a loose reference (from a research agent's summary of https://arxiv.org/html/2509.21557v2 and related papers; I did not re-open the SymGen paper).
- citefact (MIT licence) checks first whether each direct quote is verbatim in its cited source (normalized, then fuzzy), and uses an LLM only for the claim check. https://pypi.org/project/citefact/
- A verifier write-up: extract each quote, pair it with the citation that follows it, search the cited source, exact match first; a quote found elsewhere but not in the cited source is still an error. https://aijourn.com/a-citation-verification-framework-for-llms-in-sensitive-domains/
- Community opinion, Reddit (thin: 1 on-topic thread in 3 searches, r/LocalLLaMA): don't let the model write citations at all; extract them into a list, use placeholders, reinject them in code, and the verifier becomes a string diff (u/Dizzy-Cantaloupe8892, client work). Others: give each chunk an anchor ID and run the search outside the LLM; gate on whether the cited passage supports the claim, not on model confidence (a small n=24 test). https://reddit.com/r/LocalLLaMA/comments/1uolb4y/local_llm_for_legaldocument_adaptation_keeps/
- Takeaway: every source puts the pairing of quote and source in code (a pointer, an anchor, an exact match) and keeps the model for the "does it support the claim" part. Options A and B do that.

## Options
- A. In start-planner-run, for each "PATH:LINE says: TEXT" in the rendered items, add PATH:LINE as its own Evidence entry and put "(evidence N)" right after TEXT (the #4084 and #4114 tag rules). The gate then opens the real line, and the pair no longer depends on the model (chosen).
- B. Before posting, check each "PATH:LINE says: TEXT" against that line of origin/main (spaces collapsed); drop the item, or only that quote, when TEXT is not on the line. A false quote never reaches the gate, so it cannot cost the tick (chosen).
- C. Tell the drafter to write the tags itself: model-dependent again.
- D. Exempt planner posts from the gate: rejected, decision 0252 keeps P0 card text checked.

## Fix
Delegated as a worker card (part of #1728): A and B, each with a test that fails without it (tools/run-mutation).
