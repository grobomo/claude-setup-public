# Lesson: moving a live element into a list that is rebuilt needs a hand-back step (#400)

The status blocks (#cstat) were moved into the Now list (#nowl) to sit on their card. But show() empties #nowl on every refresh, which would destroy the moved blocks, and cstat() empties #cstat, which would leave stale copies in #nowl. Fix: one attach() that first returns every block to its home, then places the working ones; both rebuilders call it (show() hands back first, cstat() removes old copies first). Also CSS scoped to the old parent (`#cstat .cr`) silently stops matching once the element moves, and list filters that treat every child as a row (unread filter) must skip the moved element.

Check: grep every selector and loop that names the old parent or walks the new parent's children (`grep -n 'cstat\|nowl'`).
