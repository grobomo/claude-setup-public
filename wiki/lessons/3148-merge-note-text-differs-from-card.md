# Lesson: check the real text a tool writes before matching on it; the card said "merged into item:" but tools/secretary writes "merged into item N" (#3148)
Topics: testing

The card asked to skip notes starting with 'merged into item:'. `grep -n "merged into" tools/secretary` shows the note is `f"merged into item {iid}"` (no colon), so a literal match would never skip anything. The reader matches the prefix "merged into item", which covers both. Rule: grep the writer for the exact string before coding a match from a card's wording.
