# Lesson: when a gate refuses one item of a batch post, drop that item and post the rest, instead of rewording or losing the whole batch (#3395)
Topics: workers testing

The planner posts up to 8 draft cards in one comment. A claim-gate refusal named one line, but the whole post was reworded or lost. The gate's reason quotes the refused text, so a substring match maps it back to the card it came from. Match on the line without its "N. " number so a renumbered post still hits. Keep the old path (one reword call) for a reason that quotes no card, like "no evidence entry".
