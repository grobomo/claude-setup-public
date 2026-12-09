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
