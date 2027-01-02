// #4776: the wiki follows the app's one theme setting (the list's
// Settings "Dark mode" switch saves "mode" = "dark" or "light" in
// localStorage). No button here. Loaded in <head> so the choice is
// applied before the page paints. Nothing saved: follow the system.
(function () {
  var m = null;
  try { m = localStorage.getItem("mode"); } catch (e) { }
  if (m === "dark" || m === "light") {
    document.documentElement.setAttribute("data-theme", m);
  }
})();
