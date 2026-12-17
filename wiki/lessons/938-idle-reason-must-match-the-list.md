# Lesson: a status reason must use the screen's own words and count (#938)

The router's "no-cards" means "no card a worker may take". The list showed 22 Queued cards, so "no cards queued" looked wrong (#823). Fix: count with the same rule the list uses (status Queued, not in a Needs group) and name the part workers skip.

Check: for any reason text, find the other screen that shows the same thing and compute the number from the same data. Test the count with a board that has every odd case (Now, asked, PR, no label).
