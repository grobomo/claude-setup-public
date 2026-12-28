// #2881: light/dark theme for the wiki. Loaded in <head> so the saved choice
// is applied before the page paints. No choice saved: the CSS follows the
// system (prefers-color-scheme). The button on the top bar saves the choice.
(function () {
  var KEY = "wiki-theme", root = document.documentElement;
  function saved() { try { return localStorage.getItem(KEY); } catch (e) { return null; } }
  function system() {
    return matchMedia("(prefers-color-scheme: dark)").matches ? "dark" : "light";
  }
  function now() { return root.getAttribute("data-theme") || system(); }
  var s = saved();
  if (s === "dark" || s === "light") root.setAttribute("data-theme", s);
  document.addEventListener("DOMContentLoaded", function () {
    var b = document.getElementById("theme");
    if (!b) return;
    function label() { b.textContent = now() === "dark" ? "Light mode" : "Dark mode"; }
    b.onclick = function () {
      var n = now() === "dark" ? "light" : "dark";
      root.setAttribute("data-theme", n);
      try { localStorage.setItem(KEY, n); } catch (e) { }
      label();
    };
    label();
  });
})();
