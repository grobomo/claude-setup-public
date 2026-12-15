# Lesson: a CSS rule written for one page also styles the same id on other pages; check each page that reuses the id (#512)

The Receptionist page reuses `<nav id="links">` from the todo list. On the list, `#links` is sticky with a negative top margin and a background, to tuck under the title. On the chat page the same rule pulled the links up over the last line of the subtitle and painted over it, so "...cannot change anything)." looked cut off. Nothing in the chat page's own CSS was wrong, so searching that page's rules found nothing; the cause was the shared `#links` rule. Fix: a page-scoped override (`#chathdr #links{position:static;margin:0;padding:0}`), which beats `#links` because two ids outrank one.

Check: when text looks clipped, grep the CSS for every id and class of the elements next to it, not only the page's own rules; a browser test that compares the text's bottom with the next element's top (`getBoundingClientRect`) catches the overlap.
