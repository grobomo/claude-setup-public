# Lesson: when a gate refuses fixed text the bot always adds, drop that text, not the content around it (#3627)
Topics: runner testing

The planner mapped gate reasons only to items, so a reason that quoted the How-to-read header (#3602) matched no item and every retry repeated the same header and was refused again. Check reasons against fixed boilerplate first; then only the other reasons pick items.
