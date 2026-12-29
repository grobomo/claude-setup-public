# 0050: the daily reflection could not quote an RCA line
<!-- Index: RCA 0050: reflection RCA quote refused || the evidence bundle held only DIR files; wiki path:line cites now become Evidence entries (#4101) -->

Found: 2026-12-29, planner draft dl-12444867, card #4101 (part of #1728).

## Symptom
On 2026-12-29 the daily reflection quoted "No duration in the chat log, no alarm on reply time." from wiki/rca/0035-receptionist-slow.md:25. The claim gate refused that part: the quote was in no Evidence entry.

## Cause chain
1. Why refused? check-claims judges each claim against one Evidence entry (lesson 1950). The post had one entry: the kept bundle of fact files.
2. Why was the RCA not in the bundle? fact_names() in post-daily-reflection.py keeps only top-level regular files of DIR (os.path.isfile); wiki pages are not in DIR at all.
3. Why was a wiki cite not its own entry? evidence_part() listed only the bundle; a path:line in the prose was never copied to the Evidence list, though the gate already accepts and checks repo-relative path:line entries.
4. Why did the design miss it? The bundle (#2089, #2127) was built for the day's own fact files; quoting the wiki came later with RCA-aware prompts.
5. Why no fallback? A refused part is dropped or split (#2112), not repaired.

## Why nothing caught it
No test posts a reflection that cites a file outside DIR; the tests use a fake hook that passes everything.

## Options
- Copy DIR/rca/* or the named wiki pages into the bundle: bigger bundle, one entry judged for every claim, duplicates main.
- Cite wiki/PATH.md:LINE on main as its own Evidence entry (chosen): the gate already checks it exists (entry_problem), it is one token, the router can open it.

## Fix
keep_facts() adds each wiki/PATH.md:LINE the comment names, and that exists, as an extra entry (wiki_cites). Test: tests/test_daily_reflection_quotes_rca.sh.
