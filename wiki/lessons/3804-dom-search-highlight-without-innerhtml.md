# Lesson: highlight search hits by splitting text nodes, never innerHTML (#3804)
Topics: comms-app
<!-- Index: Lesson 3804: highlight hits by splitting text nodes || chat search -->

Walk the text nodes (TreeWalker), split each around a match and wrap the match in a mark; chat text then never becomes HTML. Clearing is replaceWith(text) plus normalize(). Gotcha: collect the nodes first, then edit, or the walker skips nodes. Skip labels and buttons so the search finds only message text.
