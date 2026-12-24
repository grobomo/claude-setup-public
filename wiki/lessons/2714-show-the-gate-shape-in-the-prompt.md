# Lesson: a prompt passes a claim gate only when it shows the one line shape the gate proves in code (#2714)
Topics: workers testing

- Wrong: the drafter prompt said "state every fact as a verbatim quote". Drafts still opened with a plain summary sentence and bold headers that stated facts, and the gate turned each into a claim its model judge called "no" or "unclear". 5 of 5 replayed drafts were refused (2 to 4 reasons each); 11 of 11 in the live tick.
- Why: the gate (tools/check-claims) proves a line in code, with no model call, only if the line is just a "..." quote plus "(evidence N)" and the quote is word for word in entry N (#2252). Every other fact goes to a model that rejects paraphrase.
- Fix: the prompt now shows that exact line, forbids facts in lead, summary and header lines, and forbids facts after "because" or a colon inside an "I think". Same 5 items: 4 of 5 first drafts allowed, checks 2-18 s instead of 31-49 s (fewer model calls).
- Rule: when output must pass a checker, put the checker's cheapest passing shape in the prompt as a literal example, then replay real items through the real checker to count.
- Also: a path:line entry reads the live tree, so a later replay of an old draft can differ from what the tick saw (line 150 of tools/claim_gate.py moved after #2707). Replay soon, or cite a commit sha.
