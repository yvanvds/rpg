/* @ds-bundle: {"format":4,"namespace":"BrassVellum","components":[{"name":"Window"},{"name":"Button"},{"name":"Bar"},{"name":"Dial"},{"name":"Slot"},{"name":"Tooltip"},{"name":"Dialogue"},{"name":"Tabs"},{"name":"Field"},{"name":"List"},{"name":"Parchment"},{"name":"Toast"},{"name":"Keycap"},{"name":"Divider"},{"name":"Hud"}]} */
/* Brass & Vellum — tiny vanilla helpers for the CSS components. No dependencies, no network. */
window.BrassVellum = (function () {
  "use strict";

  // Interface glyphs: 24x24, stroked with currentColor. Render with icon(name).
  var glyphs = {
    close: '<path d="M6 6l12 12M18 6L6 18"/>',
    check: '<path d="M5 12.5l4.5 4.5L19 7"/>',
    "chevron-down": '<path d="M6 9l6 6 6-6"/>',
    "chevron-right": '<path d="M9 6l6 6-6 6"/>',
    plus: '<path d="M12 5v14M5 12h14"/>',
    minus: '<path d="M5 12h14"/>',
    gear: '<circle cx="12" cy="12" r="3.2"/><circle cx="12" cy="12" r="6.8"/><path d="M12 2.5v2.7M12 18.8v2.7M2.5 12h2.7M18.8 12h2.7M5.3 5.3l1.9 1.9M16.8 16.8l1.9 1.9M5.3 18.7l1.9-1.9M16.8 7.2l1.9-1.9"/>',
    quill: '<path d="M20 4c-6.5 1-11.5 6-13.5 13L5 20l3-1.5C15 16.5 19 11 20 4z"/><path d="M7.5 16.5L14 10"/>',
    scroll: '<path d="M7 4h11a2 2 0 0 1 0 4h-1v10a2 2 0 0 1-2 2H6a2 2 0 0 1 0-4h1z"/><path d="M10 9h4M10 12.5h4"/>',
    map: '<path d="M3 6l6-2 6 2 6-2v14l-6 2-6-2-6 2z"/><path d="M9 4v14M15 6v14"/>',
    bag: '<path d="M8 8V6a4 4 0 0 1 8 0v2"/><path d="M5 8h14l-1 12H6z"/>',
    hourglass: '<path d="M7 3h10M7 21h10M8 3c0 5 8 5 8 9s-8 4-8 9M16 3c0 5-8 5-8 9s8 4 8 9"/>'
  };

  // Placeholder item art (48x48, token-coloured). Real games ship painted raster icons; these stand in.
  var S = function (fill, extra) { return 'style="fill:var(--' + fill + ')' + (extra || "") + '"'; };
  var art = {
    potion: '<rect x="19" y="3" width="10" height="5" rx="1" ' + S("brass-500") + '/><path d="M20 8h8v8c6 2 10 7 10 13a14 14 0 0 1-28 0c0-6 4-11 10-13z" ' + S("iron-700", ";stroke:var(--brass-700);stroke-width:1.5") + '/><path d="M13 29a11 11 0 0 0 22 0c0-1.2-.1-2.2-.4-3.2H13.4c-.3 1-.4 2-.4 3.2z" ' + S("health-500") + '/><path d="M16.5 24.5c1-2.2 3.2-4 5.5-4.6" style="fill:none;stroke:var(--brass-100);stroke-width:1.6;stroke-linecap:round;opacity:.6"/>',
    mana: '<rect x="19" y="3" width="10" height="5" rx="1" ' + S("brass-500") + '/><path d="M20 8h8v8c6 2 10 7 10 13a14 14 0 0 1-28 0c0-6 4-11 10-13z" ' + S("iron-700", ";stroke:var(--brass-700);stroke-width:1.5") + '/><path d="M13 29a11 11 0 0 0 22 0c0-1.2-.1-2.2-.4-3.2H13.4c-.3 1-.4 2-.4 3.2z" ' + S("mana-500") + '/><path d="M16.5 24.5c1-2.2 3.2-4 5.5-4.6" style="fill:none;stroke:var(--brass-100);stroke-width:1.6;stroke-linecap:round;opacity:.6"/>',
    blade: '<path d="M40 4h4v4L22 30l-4-4z" ' + S("iron-300", ";stroke:var(--iron-700);stroke-width:1") + '/><path d="M41 5L20 26" style="stroke:var(--brass-100);stroke-width:1;opacity:.5"/><path d="M13 24l11 11-2.5 2.5-11-11z" ' + S("brass-500", ";stroke:var(--brass-900);stroke-width:1") + '/><path d="M17 31l-8 8" style="stroke:var(--copper-500);stroke-width:4;stroke-linecap:round"/><circle cx="7.5" cy="40.5" r="3.5" ' + S("brass-300", ";stroke:var(--brass-900);stroke-width:1") + '/>',
    gear: '<circle cx="24" cy="24" r="17" style="fill:none;stroke:var(--brass-500);stroke-width:6;stroke-dasharray:5.5 3.4"/><circle cx="24" cy="24" r="14" ' + S("brass-500", ";stroke:var(--brass-900);stroke-width:1") + '/><circle cx="24" cy="24" r="9" ' + S("brass-300") + '/><circle cx="24" cy="24" r="4.5" ' + S("surface-well", ";stroke:var(--brass-900);stroke-width:1") + '/>',
    scroll: '<rect x="11" y="10" width="26" height="28" ' + S("vellum-100", ";stroke:var(--vellum-ink-muted);stroke-width:1") + '/><rect x="8" y="7" width="32" height="6" rx="3" ' + S("vellum-300", ";stroke:var(--vellum-ink-muted);stroke-width:1") + '/><rect x="8" y="35" width="32" height="6" rx="3" ' + S("vellum-300", ";stroke:var(--vellum-ink-muted);stroke-width:1") + '/><path d="M16 19h16M16 24h16M16 29h10" style="stroke:var(--vellum-ink-muted);stroke-width:1.5"/><circle cx="33" cy="33" r="4" ' + S("wax-red") + '/>',
    gem: '<path d="M14 8h20l8 10-18 24L6 18z" ' + S("rarity-epic", ";stroke:var(--brass-900);stroke-width:1") + '/><path d="M6 18h36M14 8l10 34M34 8L24 42M18 18l6-10 6 10" style="fill:none;stroke:rgba(255,255,255,.35);stroke-width:1"/>',
    coin: '<circle cx="24" cy="24" r="15" ' + S("xp-500", ";stroke:var(--brass-900);stroke-width:1.5") + '/><circle cx="24" cy="24" r="10.5" style="fill:none;stroke:var(--xp-300);stroke-width:1.5"/>',
    bust: '<circle cx="60" cy="50" r="22" ' + S("iron-500") + '/><path d="M18 132c3-30 20-46 42-46s39 16 42 46z" ' + S("iron-500") + '/><circle cx="68" cy="48" r="7" style="fill:none;stroke:var(--brass-300);stroke-width:2"/>'
  };

  function icon(name) {
    if (!glyphs[name]) return "";
    return '<svg class="bv-glyph" viewBox="0 0 24 24" aria-hidden="true" focusable="false">' + glyphs[name] + "</svg>";
  }
  function item(name) {
    if (!art[name]) return "";
    var vb = name === "bust" ? "0 0 120 120" : "0 0 48 48";
    return '<svg class="bv-art" viewBox="' + vb + '" aria-hidden="true" focusable="false">' + art[name] + "</svg>";
  }
  function clamp01(v) { v = Number(v); return v < 0 ? 0 : v > 1 ? 1 : (v || 0); }

  // Bars and dials: el carries --value (0..1). Pass current/max to also update the number and ARIA.
  function setValue(el, current, max) {
    var v = max ? current / max : current;
    el.style.setProperty("--value", clamp01(v));
    var meter = el.matches("[role=meter],[role=progressbar]") ? el : el.querySelector("[role=meter],[role=progressbar]");
    if (meter && max) { meter.setAttribute("aria-valuenow", current); meter.setAttribute("aria-valuemax", max); }
    var num = el.querySelector(".bv-bar__num,.bv-dial__value");
    if (num && max) num.textContent = el.classList.contains("bv-dial") ? Math.round(clamp01(v) * 100) + "%" : current + " / " + max;
  }

  // Slot cooldown: fraction remaining 0..1; label optional (e.g. "3").
  function setCooldown(slot, fraction, label) {
    var cd = slot.querySelector(".bv-slot__cooldown");
    if (!fraction) { if (cd) cd.remove(); return; }
    if (!cd) { cd = document.createElement("span"); cd.className = "bv-slot__cooldown"; slot.appendChild(cd); }
    cd.style.setProperty("--cd", clamp01(fraction));
    cd.textContent = label == null ? "" : label;
  }

  function bindRange(input) {
    function upd() {
      var min = Number(input.min || 0), max = Number(input.max || 100);
      input.style.setProperty("--value", (Number(input.value) - min) / (max - min || 1));
    }
    input.addEventListener("input", upd); upd();
  }

  // Tabs: role=tablist > role=tab[aria-controls]; arrow keys move, Enter/click selects.
  function tabs(list) {
    var all = Array.prototype.slice.call(list.querySelectorAll("[role=tab]"));
    function select(tab) {
      all.forEach(function (t) {
        var on = t === tab;
        t.setAttribute("aria-selected", on ? "true" : "false");
        t.tabIndex = on ? 0 : -1;
        var panel = t.getAttribute("aria-controls") && document.getElementById(t.getAttribute("aria-controls"));
        if (panel) panel.hidden = !on;
      });
    }
    all.forEach(function (t, i) {
      t.addEventListener("click", function () { select(t); });
      t.addEventListener("keydown", function (e) {
        var j = e.key === "ArrowRight" ? i + 1 : e.key === "ArrowLeft" ? i - 1 : e.key === "Home" ? 0 : e.key === "End" ? all.length - 1 : null;
        if (j === null) return;
        e.preventDefault(); var n = all[(j + all.length) % all.length]; select(n); n.focus();
      });
    });
    select(all.filter(function (t) { return t.getAttribute("aria-selected") === "true"; })[0] || all[0]);
  }

  // Fill [data-bv-icon] / [data-bv-art] placeholders and wire ranges and tabs under root.
  function mountAll(root) {
    root = root || document;
    Array.prototype.forEach.call(root.querySelectorAll("[data-bv-icon]"), function (el) { el.outerHTML = icon(el.getAttribute("data-bv-icon")); });
    Array.prototype.forEach.call(root.querySelectorAll("[data-bv-art]"), function (el) { el.outerHTML = item(el.getAttribute("data-bv-art")); });
    Array.prototype.forEach.call(root.querySelectorAll("input.bv-range"), bindRange);
    Array.prototype.forEach.call(root.querySelectorAll(".bv-tabs[role=tablist]"), tabs);
  }

  return {
    version: "1.0.0",
    rarities: ["common", "uncommon", "rare", "epic", "legendary"],
    glyphNames: Object.keys(glyphs),
    artNames: Object.keys(art),
    icon: icon,
    item: item,
    setValue: setValue,
    setCooldown: setCooldown,
    bindRange: bindRange,
    tabs: tabs,
    mountAll: mountAll
  };
})();
