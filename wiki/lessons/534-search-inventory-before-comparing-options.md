# Lesson: before comparing the options a card lists, search the inventory and decisions for one the project already owns (#534)

Card #534 asked to compare three ways to get a browser for the app-pages check: install Playwright, use CI, or curl only. A grep of `wiki/inventory/dependencies.md` for "chrom" showed a fourth: the #187 browser container, already vetted (decisions 0043/0044), pinned, memory-capped and able to take screenshots. It became the recommendation: no new install, and it beats all three listed options on trust and RAM.

The card's list was written before anyone looked; a list of options is a starting point, not the full set. Reusing a vetted part also skips a whole rule 6 review.

Rule: before weighing options, grep the inventory, the decisions index and the modules for the capability (here: browser, chrom, screenshot). Add what you find as an option, and say where you found it.

Check:

```
grep -n -i chrom \
  wiki/inventory/dependencies.md
ls wiki/decisions | grep -i brows
```
