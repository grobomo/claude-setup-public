# Lesson: when a tap opens a panel above the fold, scroll it into view only if it is off-screen (#1157)

Use scrollIntoView with the target's existing scroll-margin-top so sticky bars do not cover it. Do nothing when it is visible, and never scroll on close. In a browser test, pad the page with a tall div to make it scrollable.
