# Lesson: when a page rule is "same on every page", test every page in a real browser and measure (#3978)
Topics: comms-app testing

A shared header is only "the same everywhere" if a browser check taps it on every page. The check measures the row (one line, no overflow, left of "?") and taps home (and the theme button where a page has one) on the list, a case, chat, sketch, alerts and a wiki page, at 390 and 375 px. When the local browser cannot run (#694), CI take-screenshots is the browser: push, then read its PNGs. Move shared constants (the dark palette) into the shared module so a page cannot drift.

**Lesson:** do the pixel sum before a CSS tweak. A first try (#3583, closed) gave the list a theme button; CI measured home ending at 140 px and the button at 184 px at 375 px, so the icons wrapped, and two blind tweaks saved too little. Keep only the parts that passed (palette, header taps) and do not touch the list header design (#281, #196).
