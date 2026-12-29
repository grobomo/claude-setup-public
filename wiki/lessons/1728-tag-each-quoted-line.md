# Lesson: when a post quotes a file line, cite that line as its own tagged Evidence entry, or the gate guesses (#1728)
Topics: planner board-and-github
<!-- Index: Lesson: cite each quoted file line as its own tagged entry (#1728) -->

The planner drafts write facts as "PATH:LINE says: TEXT", but start-planner-run listed only one Evidence entry, its own kept tick file, and added no "(evidence N)" tags. The claim gate then left the pairing to a model, and 11 of 73 ticks in 24 h were refused for "no evidence entry", one of them a true quote of collect-planner-feeds line 68 (wiki/rca/0055-planner-quotes-without-entries.md).

- Pattern: the code that builds a post turns each PATH:LINE it quotes into an Evidence entry and puts "(evidence N)" right after the quote. The pair is then fixed in code, not picked by a model.
- Pattern: check the quote against the line before posting (exact match, spaces collapsed); a quote that is not there costs one item, not the post.
- Gotcha: a fix for one fixed line (How-to-read, #3672) does not reach the drafted lines that use the same form; grep for every place the form is written.
