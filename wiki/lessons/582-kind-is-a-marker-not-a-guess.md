# Lesson: carry a card's kind in an explicit marker, never guess from its words (#582)

The app must tell "approve a gsu run" from "decide something". The words of an ask do not say it: "deploy now?" can be a decision and "run | later" can be an approval. So the writer (tools/approval-queue) adds `<!-- ask-kind: approval -->` and the app only reads that marker, plus the board status "Pending approval".

- The marker must not match the ask regex (`ask:` vs `ask-kind:`), or it would become a second question.
- Changing a list field from a bool (`dot`) to a string (`grp`) breaks every test and JS that read it. Grep the field in tests and page JS first (here: 12 shell checks).
- Check: a test with the same words and no marker must stay "Needs decision".
