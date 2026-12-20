# Plan: sticky list header, search on scroll-up (#175)
<!-- Index: Sticky list header, search on scroll-up (#175) || live -->

Status: done 2026-12-11 (#175).

Ask (user, #175, final version): only the title bar (with its icons) floats. Usage, search, Claude status and pinned issues scroll away. Scrolling up brings the search bar back. The existing back-to-top button grows to "back to top ^" while scrolling up and shrinks back to "^" while scrolling down.

## Research (rule 7)
- GitHub: the common pattern is a scroll listener that compares the position with the last one and toggles a class; [headroom.js](https://github.com/hacknug/headroom.js) is the packaged version, with a "tolerance" dead zone against jitter. Other copies: [gist](https://gist.github.com/BulatSa/bab9a610e1b119aa3e52f35014c980f0), [DEV tutorial](https://dev.to/dailydevtips1/show-and-hide-a-header-based-on-scroll-direction-19fa).
- Reddit (community opinion, [r/webdev thread](https://reddit.com/r/webdev/comments/1y7c1dy/) on a bar that shrinks on scroll-down and grows on scroll-up): respect reduced motion, keep the accessible label in the compact state, avoid reflow, keep the tap target full size.

## Choice
No library: about ten lines in the shared `top.js`, no new dependency. CSS `position:sticky` (no layout jump: the element keeps its place in the flow).
- `body.list h1` is sticky at the top.
- Scroll direction with an 8 px dead zone sets `body.sup` (scrolled up); then `#sbar` is sticky just under the title (`--hh` = title height, measured).
- Same direction flag sets `#totop.wide`, which shows the "back to top" label. No animation, so nothing for reduced motion to switch off; the button keeps its aria-label and stays at least 44 px.

## Tests
- FH1, FH2 (server strings), TT1 and D1 updated.
- CI Playwright (390 px): scroll down -> title at top 0, search off screen, button narrow; scroll up -> search right under the title, button at least 80 px wide (screenshot 7b-scroll-up).
- Mutants: search bar not sticky (FH1 fails); wide on scroll-down (FH2 fails).

## Undo
Revert the commit; restart comms-app.
