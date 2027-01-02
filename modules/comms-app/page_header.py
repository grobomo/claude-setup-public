"""One page header for every comms-app page and the wiki viewer (#3913).

The user on #2881: the header must be the same code on all pages. Each
page calls page_header(); no page writes its own <h1> header. Stdlib
only, so the wiki viewer (a separate script) can import it by path.

The header: home link "Claude todo" (id home) and the page name. An optional back link follows it. The output
has no { or }, so it can sit inside a str.format() page template.
"""
import html

HOME_TITLE = "Back to the todo list"

# Dark-mode colour variables, the one palette for every comms-app page
# (#3978): body.dark switches these; pages use var(--bg) etc.
DARK_CSS = ('body.dark{--bg:#15171a;--fg:#e4e6ea;--muted:#9aa0a8;--line:#33373d;--card:#1d2024;--claude:#1f2733;--chat:#2e3540;--chipon:#2a3a52;--w-gold:#3a3010;--w-gold-sh:#d9b43a;--w-blue:#1c2a40;--w-blue-sh:#4a86e0;--w-green:#1b3322;--w-green-sh:#45a552;--w-purple:#2e2342;--w-purple-sh:#9467d8;--w-black:#0b0b0b;--w-black-sh:#9aa0a8}')

# #3913: on a 375 px phone the row (home, name, the chat icon help.js
# adds) must stay left of the fixed "?" (#215, #217): the name shrinks
# with an ellipsis, and if the row is still too wide it wraps instead of
# running under "?".
CSS = ("#apphdr{min-width:0;flex-wrap:wrap}"
       "#apphdr .pname{margin-left:.5em;font-weight:normal;min-width:0;"
       "flex:0 1 auto;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}"
       # The list header must stay one row, icons beside "?" (#217,
       # #956): no wrap there. A shown P0 bar (flex-basis 100%) still
       # needs its own row, or nowrap pushes it off-screen (#384).
       "body.list #apphdr{flex-wrap:nowrap}"
       "body.list #apphdr:has(#p0bar:not([hidden])){flex-wrap:wrap}"
       "body.hashelp.list #links{padding-right:max(3.4em,56px)}")


# #4796: the list's top-block buttons and P0 bar, shared with the wiki.
LIST_ICONS = ('<span id="hicons"><button id="refresh" title="Refresh"><svg width=".75em" height=".75em" viewBox="0 0 16 16" aria-hidden="true"><path d="M13.5 8A5.5 5.5 0 1 1 11.9 4.1" fill="none" stroke="currentColor" stroke-width="1.5"/><polyline points="8.4,4.1 11.9,4.1 11.9,0.6" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/></svg></button><button id="new" title="New issue">+</button><button id="gear" title="Settings" hidden><svg width=".75em" height=".75em" viewBox="0 0 16 16" aria-hidden="true"><circle cx="8" cy="8" r="5" fill="none" stroke="currentColor" stroke-width="1.5"/><circle cx="8" cy="8" r="2" fill="none" stroke="currentColor" stroke-width="1.5"/><line x1="13.0" y1="8.0" x2="15.0" y2="8.0" stroke="currentColor" stroke-width="2" stroke-linecap="round"/><line x1="11.5" y1="11.5" x2="12.9" y2="12.9" stroke="currentColor" stroke-width="2" stroke-linecap="round"/><line x1="8.0" y1="13.0" x2="8.0" y2="15.0" stroke="currentColor" stroke-width="2" stroke-linecap="round"/><line x1="4.5" y1="11.5" x2="3.1" y2="12.9" stroke="currentColor" stroke-width="2" stroke-linecap="round"/><line x1="3.0" y1="8.0" x2="1.0" y2="8.0" stroke="currentColor" stroke-width="2" stroke-linecap="round"/><line x1="4.5" y1="4.5" x2="3.1" y2="3.1" stroke="currentColor" stroke-width="2" stroke-linecap="round"/><line x1="8.0" y1="3.0" x2="8.0" y2="1.0" stroke="currentColor" stroke-width="2" stroke-linecap="round"/><line x1="11.5" y1="4.5" x2="12.9" y2="3.1" stroke="currentColor" stroke-width="2" stroke-linecap="round"/></svg></button></span><div id="p0bar" role="status" hidden></div>')

# #4811: the list's status row (usage text, alarm chip) and the chat
# icon, shared with the wiki. The list puts USAGE_ROW in its template,
# TOP_JS at the top of app.js, CHAT_SVG in help.js's chat button.
USAGE_ROW = '<button id="usage" type="button" aria-expanded="false" aria-controls="sdet"></button>'  # noqa: E501
CHAT_SVG = ('<svg width=".75em" height=".75em" viewBox="0 0 16 16" aria-hidden="true"><path d="M1.5 2.5h8v5h-5l-2.5 2v-2h-.5z" fill="none" stroke="currentColor" stroke-width="1.3" stroke-linejoin="round"/><path d="M11 5.5h3.5v5H14v2l-2.5-2H7v-1.5" fill="none" stroke="currentColor" stroke-width="1.3" stroke-linejoin="round"/></svg><span>chat</span>')

# hdrUrow fills the #usage row from the api/usage text (ut), the
# api/status alarm (alr) and stop flag (stp); sop: open arrow.
# hdrP0 is the P0 bar text for card n (wk: worker count, cnt: on P0).
TOP_JS = r"""function hdrSpan(c,x){var e=document.createElement("span");e.className=c;e.textContent=x;return e}
function hdrUrow(U,ut,alr,stp,sop){var n=alr&&alr.state!="ok"&&alr.state!="off"&&alr.state!="checking"?(alr.lines||[]).length||1:0;U.textContent="";
 if(!ut&&!alr&&!stp)return;U.appendChild(hdrSpan("ut",ut));
 if(stp)U.appendChild(hdrSpan("uc bad","Stopped"));if(n)U.appendChild(hdrSpan("uc bad","Alarm "+n));else if(alr)U.appendChild(hdrSpan("uc",alr.state=="checking"?"Alarm checking":"Alarm OK"));
 U.appendChild(hdrSpan("ua",sop?"\u25b4":"\u25be"))}
function hdrP0(n,p0,wk,cnt){return "All hands: #"+n+(p0&&p0.pending&&p0.card==n?" (waiting for plan)":"")+(wk?" - "+cnt+" of "+wk+" workers on P0":"")}
"""

# #4805/#4811: the wiki page's top block. Refresh reloads; + goes to
# the app root (the #home link), where new issues are made; the usage
# row and P0 bar read the same live api/usage, api/status and api/p0
# as the list (decision in the PR of #4811); the chat icon opens chat.
HEADER_JS = "// Generated from page_header.HEADER_JS (#4805). Do not edit.\n" + TOP_JS + r"""(function () {
  var g = function (i) { return document.getElementById(i); };
  var r = g("refresh"), n = g("new"), home = g("home"), U = g("usage"), R = g("p0bar"), hi = g("hicons");
  var h = home ? home.getAttribute("href") : "../";
  if (r) r.addEventListener("click", function () { location.reload(); });
  if (n && home) n.addEventListener("click", function () { location.href = h; });
  if (hi) { var t = document.createElement("button"); t.id = "chattab"; t.title = "Chat"; t.innerHTML = CHAT_SVG_;
    t.addEventListener("click", function () { location.href = h + "chat"; }); hi.appendChild(t); }
  var j = function (u) { return fetch(h + u).then(function (x) { if (!x.ok) throw x.status; return x.json(); }); };
  var ut = "", alr = null, stp = false;
  var draw = function () { if (U) hdrUrow(U, ut, alr, stp, false); };
  if (U) U.addEventListener("click", function () { location.href = h; });
  j("api/usage").then(function (d) { ut = d.text || ""; draw(); }).catch(function () {});
  j("api/status").then(function (d) { alr = d.alarm || null; stp = !!(d.stop && d.stop.on); draw(); }).catch(function () {});
  j("api/p0").then(function (d) { var c = d && d.card; if (R && c) { R.textContent = hdrP0(c, d, 0, 0); R.hidden = false; } }).catch(function () {});
})();
""".replace("CHAT_SVG_", repr(CHAT_SVG))


def links_row(home="./"):
    """#4776: the wiki/sketch/chat row, the same code on the list and on
    wiki pages. home: href of the app root."""
    h = html.escape("" if home == "./" else home)
    return (f'<nav id="links"><a id="wikilink" href="{h}wiki/">wiki</a> '
            f'<a id="sketchlink" href="{h}sketch">sketch</a> '
            f'<a id="chatlink" href="{h}chat">chat</a> '
            f'<a id="askslink" href="{h}open-asks">asks</a></nav>')  # #5117


def page_header(name="", home="./", back=None, icons="", wrap=None,
                after="", links=False):
    """The header HTML. name: page name after the home link ("" on the
    list page). home: href of the app root. back: (href, text) of a
    back link shown under the header, or None. icons: trusted HTML put
    in the h1 after the page name (the list's and chat's #hicons row,
    the list's #p0bar). wrap: id of a <header> around the h1 (chat uses
    "chathdr" for its sticky block); after: trusted HTML inside that
    <header>, after the h1. links: True adds the wiki/sketch/chat row
    under the h1 (list and wiki pages). There is no theme button (#4776:
    the user never asked for one); the list's Settings has the one
    Dark mode switch."""
    h = (f'<h1 id="apphdr" class="hdr"><a id="home" href="{html.escape(home)}"'
         f' title="{HOME_TITLE}">Claude todo</a>')
    if name:
        h += f'<span class="pname">{html.escape(name)}</span>'
    h += icons + '</h1>'
    if links:
        h += links_row(home)
    if wrap:
        h = f'<header id="{html.escape(wrap)}">' + h + after + '</header>'
    if back:
        h += f'<a class="back" href="{html.escape(back[0])}">{html.escape(back[1])}</a>'
    assert "{" not in h and "}" not in h, "header must be format-safe"
    return h
