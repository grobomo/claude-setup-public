// Search for render-wiki-as-html.py (search.html only). Results are
// built with textContent, never innerHTML: page text cannot inject HTML.
(function () {
  var q = document.getElementById("q"), hits = document.getElementById("hits");
  if (!q || !hits) return;
  var data = [];
  fetch("search.json").then(function (r) { return r.json(); }).then(function (d) {
    data = d; var p = new URLSearchParams(location.search).get("q");
    if (p) { q.value = p; run(); }
  });
  function run() {
    var words = q.value.toLowerCase().split(/\s+/).filter(Boolean);
    hits.textContent = "";
    if (!words.length) return;
    data.map(function (d) {
      var t = d.t.toLowerCase(), x = d.x.toLowerCase(), s = 0;
      for (var i = 0; i < words.length; i++) {
        if (t.indexOf(words[i]) >= 0) s += 10;
        else if (x.indexOf(words[i]) >= 0) s += 1; else return null;
      }
      return { d: d, s: s, at: x.indexOf(words[0]) };
    }).filter(Boolean).sort(function (a, b) { return b.s - a.s; }).slice(0, 50)
      .forEach(function (h) {
        var li = document.createElement("li"), a = document.createElement("a");
        a.href = h.d.u; a.textContent = h.d.t; li.appendChild(a);
        if (h.d.p) { var pv = document.createElement("small"); pv.className = "priv"; pv.textContent = "PRIVATE page"; li.appendChild(pv); }
        var sm = document.createElement("small"), at = Math.max(0, h.at - 60);
        sm.textContent = (at ? "..." : "") + h.d.x.substr(at, 160) + "...";
        li.appendChild(sm); hits.appendChild(li);
      });
  }
  q.addEventListener("input", run);
})();
// #95: floating "back to top" button on every page, shown after
// scrolling down. Built with DOM calls (fixed SVG, no page text).
(function () {
  var b = document.createElement("button");
  b.id = "totop"; b.title = "Back to top";
  b.setAttribute("aria-label", "Back to top");
  b.innerHTML = '<svg width="1.2em" height="1.2em" viewBox="0 0 16 16">' +
    '<path d="M3 10.5l5-5 5 5" fill="none" stroke="currentColor" stroke-width="2"/></svg>';
  function s() { b.hidden = scrollY < 300; }
  b.onclick = function () { scrollTo({ top: 0, behavior: "smooth" }); };
  addEventListener("scroll", s, { passive: true }); s();
  document.body.appendChild(b);
})();
// #1616: comment on selected text of a page. The phone's own select
// (selectionchange) shows a "Comment" button; a double tap on a block
// selects it. Quote = W3C TextQuoteSelector {exact, prefix, suffix} over
// the concatenated text nodes of <main>. All page text goes in with
// textContent. Needs the app (/api/...); static copies show nothing.
(function () {
  var main = document.querySelector("main[data-page]");
  if (!main || !main.dataset.page || main.dataset.page === "search.md") return;
  var page = main.dataset.page, tok = "", card = null, items = [], ready = false;
  var i = location.pathname.indexOf("/wiki/");
  if (i < 0) return;
  var api = location.pathname.slice(0, i) + "/api/";
  function nodes() {
    var w = document.createTreeWalker(main, NodeFilter.SHOW_TEXT), out = [], at = 0, n;
    while ((n = w.nextNode())) {
      if (n.parentNode.closest("#cbox,#cbtn,#cold")) continue;
      out.push({ n: n, s: at }); at += n.data.length;
    }
    return { list: out, text: out.map(function (o) { return o.n.data; }).join("") };
  }
  function offset(L, node, off) {
    if (node.nodeType !== 3) {  // element boundary: the first text node at or after it
      var pt = document.createRange(); pt.setStart(node, off); pt.collapse(true);
      for (var j = 0; j < L.list.length; j++) if (pt.comparePoint(L.list[j].n, 0) >= 0) return L.list[j].s;
      return L.text.length;
    }
    for (var k = 0; k < L.list.length; k++) if (L.list[k].n === node) return L.list[k].s + off;
    return -1;
  }
  function selector() {
    var sel = getSelection();
    if (!sel || sel.isCollapsed || !sel.rangeCount) return null;
    var r = sel.getRangeAt(0);
    if (!main.contains(r.commonAncestorContainer)) return null;
    var L = nodes(), a = offset(L, r.startContainer, r.startOffset), b = offset(L, r.endContainer, r.endOffset);
    if (a < 0 || b <= a) return null;
    if (b - a > 500) b = a + 500;   // keep prefix/suffix next to the cut quote
    var ex = L.text.slice(a, b);
    if (!ex.trim()) return null;
    var h = r.startContainer.nodeType === 3 ? r.startContainer.parentNode : r.startContainer;
    return { exact: ex, prefix: L.text.slice(Math.max(0, a - 32), a),
             suffix: L.text.slice(b, b + 32), head: heading(h) };
  }
  function heading(el) {
    var x = el;
    while (x && x !== main) {
      var p = x.previousElementSibling;
      while (p) { if (/^H[1-6]$/.test(p.tagName)) return p; p = p.previousElementSibling; }
      x = x.parentNode;
    }
    return null;
  }
  var btn = document.createElement("button");
  btn.id = "cbtn"; btn.type = "button"; btn.textContent = "Comment"; btn.hidden = true;
  document.body.appendChild(btn);
  var picked = null;
  document.addEventListener("selectionchange", function () {
    var s = selector();
    if (s) picked = s;
    if (!box.hidden) return;
    btn.hidden = !(s && ready);
  });
  function select(el) {
    var r = document.createRange(); r.selectNodeContents(el);
    var s = getSelection(); s.removeAllRanges(); s.addRange(r);
  }
  var lastTap = 0, lx = 0, ly = 0;
  main.addEventListener("touchend", function (e) {   // iOS may skip dblclick
    var t = e.changedTouches[0], now = Date.now();
    if (now - lastTap < 350 && Math.abs(t.clientX - lx) < 24 && Math.abs(t.clientY - ly) < 24) {
      var el = e.target.closest ? e.target.closest("p,li,h2,h3,h4,blockquote,td") : null;
      if (el && main.contains(el)) { e.preventDefault(); select(el); }
      lastTap = 0;
    } else { lastTap = now; lx = t.clientX; ly = t.clientY; }
  });
  main.addEventListener("dblclick", function (e) {
    var el = e.target.closest("p,li,h2,h3,h4,blockquote,td");
    if (el && main.contains(el)) select(el);
  });
  var box = document.createElement("div");
  box.id = "cbox"; box.hidden = true; document.body.appendChild(box);
  function show(parts) {
    box.textContent = "";
    parts.forEach(function (p) { box.appendChild(p); });
    box.hidden = false; btn.hidden = true;
  }
  function el(tag, text) { var e = document.createElement(tag); if (text) e.textContent = text; return e; }
  function close() { box.hidden = true; box.textContent = ""; }
  btn.addEventListener("click", function () {
    var s = selector() || picked;
    if (!s) return;
    var q = el("blockquote", s.exact.length > 200 ? s.exact.slice(0, 200) + "..." : s.exact);
    var ta = el("textarea"); ta.setAttribute("aria-label", "Your comment");
    var send = el("button", "Send"), no = el("button", "Cancel"), msg = el("div");
    send.type = no.type = "button";
    no.onclick = close;
    send.onclick = function () {
      if (!ta.value.trim()) { msg.textContent = "Write a comment first."; return; }
      send.disabled = true; send.textContent = "Sending...";
      fetch(api + "wiki-comment", { method: "POST", headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ token: tok, page: page, exact: s.exact, prefix: s.prefix, suffix: s.suffix,
          anchor: s.head ? s.head.id : "", heading: s.head ? s.head.textContent : "", text: ta.value }) })
        .then(function (r) { return r.json().then(function (j) { return [r.ok, j]; }); })
        .then(function (x) {
          if (!x[0]) throw new Error(x[1].error || "failed");
          items.push({ exact: s.exact, prefix: s.prefix, suffix: s.suffix, text: ta.value });
          getSelection().removeAllRanges(); close(); paint();
        })
        .catch(function (e) { send.disabled = false; send.textContent = "Send"; msg.textContent = "Not sent: " + e.message; });
    };
    show([q, ta, send, no, msg]);
  });
  // find each stored quote; wrap it in <mark class="cm">
  function find(L, c) {
    var t = L.text, whole = c.prefix + c.exact + c.suffix, k = t.indexOf(whole);
    if (k >= 0) return k + c.prefix.length;
    var a = t.indexOf(c.exact);
    return a >= 0 && t.indexOf(c.exact, a + 1) < 0 ? a : -1;
  }
  function wrap(L, a, b, idx) {
    L.list.slice().reverse().forEach(function (o) {
      var s = Math.max(a, o.s), e = Math.min(b, o.s + o.n.data.length);
      if (e <= s) return;
      var r = document.createRange(); r.setStart(o.n, s - o.s); r.setEnd(o.n, e - o.s);
      var m = el("mark"); m.className = "cm"; m.dataset.i = idx; r.surroundContents(m);
    });
  }
  function paint() {
    main.querySelectorAll("mark.cm").forEach(function (m) {
      var p = m.parentNode; while (m.firstChild) p.insertBefore(m.firstChild, m); p.removeChild(m); p.normalize();
    });
    var old = document.getElementById("cold"); if (old) old.remove();
    var lost = [];
    items.forEach(function (c, idx) {
      var L = nodes(), a = find(L, c);
      if (a < 0) lost.push(c);
      else { try { wrap(L, a, a + c.exact.length, idx); } catch (e) { lost.push(c); } }
    });
    if (lost.length) {
      var d = el("details"); d.id = "cold"; d.appendChild(el("summary", "Comments on changed text (" + lost.length + ")"));
      lost.forEach(function (c) { var p = el("p", c.text); p.appendChild(el("blockquote", c.exact.slice(0, 200))); d.appendChild(p); });
      main.insertBefore(d, main.querySelector(".from").nextSibling);
    }
  }
  main.addEventListener("click", function (e) {
    var m = e.target.closest && e.target.closest("mark.cm");
    if (!m) return;
    var idx = m.dataset.i, here = items.filter(function (c, k) { return String(k) === idx; });
    var parts = here.map(function (c) { return el("p", c.text); });
    var x = el("button", "Close"); x.type = "button"; x.onclick = close; parts.push(x);
    show(parts);
  });
  fetch(api + "wiki-comments?page=" + encodeURIComponent(page))
    .then(function (r) { return r.ok ? r.json() : null; })
    .then(function (j) { if (!j) return; tok = j.token; card = j.n; ready = !!(j.token && j.n); items = j.comments || []; paint(); })
    .catch(function () {});
})();
// #4138: side menu page list from nav.js (one shared file, not a
// copy in every page). DOM calls and textContent only (no HTML string sinks).
(function () {
  var nav = document.querySelector("nav.side"), rows = window.WIKI_NAV;
  if (!nav || !rows) return;
  var up = nav.getAttribute("data-up") || "", here = nav.getAttribute("data-here");
  var groups = {}, names = [];
  rows.forEach(function (r) {
    if (!groups[r[2]]) { groups[r[2]] = []; names.push(r[2]); }
    groups[r[2]].push(r);
  });
  names.sort().forEach(function (g) {
    var h = document.createElement("h3"), ul = document.createElement("ul");
    h.textContent = g || "Main";
    groups[g].forEach(function (r) {
      var li = document.createElement("li"), a = document.createElement("a");
      a.href = up + r[0]; a.textContent = r[1];
      if (r[0] === here) li.className = "here";
      li.appendChild(a); ul.appendChild(li);
    });
    nav.appendChild(h); nav.appendChild(ul);
  });
})();

// #4796: the shared top block (page_header.LIST_ICONS) on a wiki page:
// refresh reloads, + opens the app's list (new issue is made there).
(function () {
  var r = document.getElementById("refresh"), n = document.getElementById("new");
  var home = document.getElementById("home");
  if (r) r.addEventListener("click", function () { location.reload(); });
  if (n && home) n.addEventListener("click", function () { location.href = home.getAttribute("href"); });
})();
