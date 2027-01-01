# Lesson: before planning a new browsing agent, read the console-runner plans: most of the locks already exist (#4733)
Topics: security wiki-and-docs

The card asked for a provider-panel browsing plan that extends security-guard and online-browsing. Those two pages do not mention the console runner (modules/console-runner, plans console-session-sign-in and console-box-image, decision 0109), which already has the page lock, deny labels, sign-in with an MFA wait, a credential time box and a hash-chained action log. A plan written from the two named pages alone would have invented a second browser stack. The new work is only the glue: a plan file, a guard approval, an independent watcher that kills, and an audit against the plan.

Check: `grep -l "console-runner" wiki/plans/*.md` before writing a plan about a provider console or agent browsing.
