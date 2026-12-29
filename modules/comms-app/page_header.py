"""One page header for every comms-app page and the wiki viewer (#3913).

The user on #2881: the header must be the same code on all pages. Each
page calls page_header(); no page writes its own <h1> header. Stdlib
only, so the wiki viewer (a separate script) can import it by path.

The header: home link "Claude todo" (id home), the page name, and a
theme button (id theme). An optional back link follows it. The output
has no { or }, so it can sit inside a str.format() page template.
"""
import html

HOME_TITLE = "Back to the todo list"

# The theme button for comms-app pages: help.js (loaded on every page)
# wires it; it toggles body.dark and saves "mode" like the list page's
# Settings switch does. The wiki viewer wires the same id in theme.js.
THEME_JS = (
    'var tb=document.getElementById("theme");if(tb){'
    'tb.title="Dark or light mode";tb.setAttribute("aria-label",tb.title);'
    'var sv=localStorage.getItem("mode");'
    'if(sv=="light")document.body.classList.remove("dark");'
    'var sh=document.body.classList.contains("list")?"":" mode";'
    'var lb=function(){tb.textContent=(document.body.classList.contains("dark")'
    '?"Light":"Dark")+sh};lb();'
    'tb.onclick=function(){var d=document.body.classList.toggle("dark");'
    'localStorage.setItem("mode",d?"dark":"light");lb()}}')

# Dark-mode colour variables, the one palette for every comms-app page
# (#3978): body.dark switches these; pages use var(--bg) etc.
DARK_CSS = ('body.dark{--bg:#15171a;--fg:#e4e6ea;--muted:#9aa0a8;--line:#33373d;--card:#1d2024;--claude:#1f2733;--chat:#2e3540;--chipon:#2a3a52;--w-gold:#3a3010;--w-gold-sh:#d9b43a;--w-blue:#1c2a40;--w-blue-sh:#4a86e0;--w-green:#1b3322;--w-green-sh:#45a552;--w-purple:#2e2342;--w-purple-sh:#9467d8;--w-black:#0b0b0b;--w-black-sh:#9aa0a8}')

# #3913: on a 375 px phone the row (home, name, theme, the chat icon
# help.js adds) must stay left of the fixed "?" (#215, #217): the name
# shrinks with an ellipsis, and if the row is still too wide it wraps
# instead of running under "?". #hicons keeps the app rule (flex:1,
# right-aligned), so chat sits at the h1's right edge, beside "?".
CSS = ("#apphdr{min-width:0;flex-wrap:wrap}"
       "#apphdr .pname{margin-left:.5em;font-weight:normal;min-width:0;"
       "flex:0 1 auto;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}"
       "#apphdr #theme{margin-left:auto;min-height:44px;font:inherit;"
       "font-size:var(--fs-s,.8em);flex:none;white-space:nowrap}"
       # The list header must stay one row, icons beside "?" (#217,
       # #956): no wrap there, so its theme button is compact (#3978:
       # fits at 375 px with home, chat and the icons). A shown P0 bar
       # (flex-basis 100%) still needs its own row, or nowrap pushes it
       # off-screen to the right (#384); this rule outranks the one above.
       "body.list #apphdr{flex-wrap:nowrap}"
       # Icon only (#3978, CI at 375: the 44.5 px text button left the
       # row 100 px tall, wrapped): a 36 px half-dark disc, text hidden
       # by a text-indent (still read by tests and screen readers). The
       # home link keeps one line (nowrap), so the row cannot wrap.
       "body.list #apphdr #theme{margin-left:.15em;padding:0;"
       "width:36px;min-width:36px;overflow:hidden;text-indent:-99em;"
       "position:relative}"
       "body.list #apphdr #theme::before{content:'';position:absolute;"
       "left:9px;top:50%;margin-top:-9px;width:14px;height:14px;"
       "border:2px solid currentColor;border-radius:50%;"
       "background:linear-gradient(90deg,currentColor 50%,transparent 50%)}"
       # nowrap only, no overflow/ellipsis (CI at 375: that gave a 2-rect
       # title, #1012; main notes it moves the header on CI fonts). The
       # width comes from the icon-only theme button and the small font.
       "body.list #apphdr #home{font-size:var(--fs-m);flex:none;"
       "white-space:nowrap}"
       # CI at 375 (#3978): #hicons (flex-wrap) shrank and wrapped its
       # icons to a 2nd line while home kept its width. Icons keep their
       # size on the list; home is nowrap, no ellipsis (#1012) so the row is 1 line.
       "body.list #apphdr #hicons{flex:0 0 auto;flex-wrap:nowrap}"
       "body.list #apphdr:has(#p0bar:not([hidden])){flex-wrap:wrap}")


def page_header(name="", home="./", back=None, icons="", wrap=None,
                after="", theme=True):
    """The header HTML. name: page name after the home link ("" on the
    list page). home: href of the app root. back: (href, text) of a
    back link shown under the header, or None. icons: trusted HTML put
    in the h1 after the theme button (the list's and chat's #hicons
    row, the list's #p0bar). wrap: id of a <header> around the h1 (chat
    uses "chathdr" for its sticky block); after: trusted HTML inside
    that <header>, after the h1. theme: False leaves out the theme
    button (no page does since #3978: the list's CSS makes it compact)."""
    h = (f'<h1 id="apphdr" class="hdr"><a id="home" href="{html.escape(home)}"'
         f' title="{HOME_TITLE}">Claude todo</a>')
    if name:
        h += f'<span class="pname">{html.escape(name)}</span>'
    if theme:
        h += '<button type="button" id="theme">Dark mode</button>'
    h += icons + '</h1>'
    if wrap:
        h = f'<header id="{html.escape(wrap)}">' + h + after + '</header>'
    if back:
        h += f'<a class="back" href="{html.escape(back[0])}">{html.escape(back[1])}</a>'
    assert "{" not in h and "}" not in h, "header must be format-safe"
    return h
