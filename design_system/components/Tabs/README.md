# Tabs

Folder tabs that switch sections inside one Window; the selected tab joins the window body and carries a brass top edge.

## Markup
```html
<div class="bv-tabs" role="tablist" aria-label="Journal sections">
  <button class="bv-tab" role="tab" aria-selected="true" aria-controls="p-quests" id="t-quests">Quests</button>
  <button class="bv-tab" role="tab" aria-selected="false" aria-controls="p-lore" id="t-lore">Lore</button>
</div>
<div class="bv-tabpanel" role="tabpanel" id="p-quests" aria-labelledby="t-quests">…</div>
<div class="bv-tabpanel" role="tabpanel" id="p-lore" aria-labelledby="t-lore" hidden>…</div>
```
`BrassVellum.tabs(listEl)` (or `mountAll`) wires click, arrow keys, Home/End and the `hidden` panels. Map gamepad shoulder buttons (LB/RB) to previous/next tab.

## Rules
- Place directly under the window title bar. 2–6 tabs, one or two words each.
- A tab may carry a count (`Quests 3`) but no icons-only tabs.
