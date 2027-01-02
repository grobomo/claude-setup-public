# RCA: a Light mode button nobody asked for, and a wiki header that is not the list's (#4776)
<!-- Index: RCA: unrequested theme button, wiki header differs from the list's || fixed in #4776, part of #4316 -->

Found: planner draft dl-96f42dec, from the user on #4316 and #2881.

## Symptom
- A theme button sat on every app page, and on the list since 2026-12-30 01:38 CST. The user (#4316): "Why ... was light mode button added here? I did not request that."
- The wiki header was its own small bar (home, "Wiki", theme), not the list's header. The user (#2881): "Just make the header the same code on all pages."

## 5 whys
1. Why a button? #2881 gave the wiki a theme toggle; #3913 copied it into page_header() for every page; #4227 added LIST_THEME to the list.
2. Why was it added? The user asked for "a light/dark mode for wiki" on #2881. It was read as a button on each page, and the later cards built on that.
3. Why did #4227 add one to the list? A planner draft. No user words ask for it.
4. Why not caught? The tests checked that the button works, never that a user asked for it.
5. Why a different wiki header? The wiki viewer built a bar first; page_header() was shared later but only for the name and home link.

## Fix (#4776)
- Theme button gone from every page (page_header, LIST_THEME, THEME_JS, wiki theme.js). The list's Settings "Dark mode" switch is the one control; the wiki follows the saved "mode".
- The wiki/sketch/chat row is one function (links_row) used by the list and wiki pages. Guards: no page renders id="theme".
- Not done here (split): the list's refresh, + and chat icons, P0 bar and usage line in the wiki header. They are filled by app.js with the list's data; sharing them needs that script split out.

## Prevention
A draft that adds a visible control must quote the user's ask. Proposed enforcer: the planner draft check refuses a UI change with no quote (follow-up card).
