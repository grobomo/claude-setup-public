# Lesson: one marker with two meanings needs a rule at each reader (#551)

The `<!-- ask: a|b -->` marker started as "Claude asks a decision". Later the How-to-test post reused it as `<!-- ask: ok|problem -->` (a test prompt). The list's "Needs you" dot only meant to count decisions (#101) but read every marker, so 42 Verify cards showed as "Needs you" (#450). The issue page must still show the buttons, so the fix went into the dot's reader (`pending_ask`), not into the shared parser.

When a syntax gains a second meaning, list every reader and decide per reader what the new meaning does. Do not change the shared parser unless all readers agree.

Check: `grep -rn "rule_question\|ask_rules.pick" modules/` shows the readers; tests OP1 to OP3 in test_serve_comms_app.sh cover the dot.
