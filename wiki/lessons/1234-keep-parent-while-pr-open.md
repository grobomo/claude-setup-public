# Lesson: a label-removing hook must check for live work first (#1234)

`board add "(from #N)"` took worker-ok off #N even while #N had an open PR being reworked, so no worker could take the send-back. Before removing a "go" signal, ask whether work is already in flight (here: an open PR naming #N). Gotcha: an existing test used a parent that now has a PR, so move old cases to a PR-less card.
