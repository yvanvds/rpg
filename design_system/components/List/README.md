# List

Selectable rows for quests, save files, shop stock and party members — plus `bv-menu`, the centred stack of large Cinzel items for the main and pause menus.

## Markup
```html
<ul class="bv-list" role="listbox" aria-label="Quests">
  <li class="bv-list__item" role="option" aria-selected="true">
    <span class="bv-list__main">
      <span class="bv-list__title">The Clockwork Heir</span>
      <span class="bv-list__meta">Main quest · Brasshollow</span>
    </span>
    <span class="bv-list__aside">3/5</span>
  </li>
</ul>

<ul class="bv-menu" aria-label="Main menu">
  <li><button class="bv-menu__item is-active">Continue</button></li>
</ul>
```
A row may start with a 40px Slot (shop, loot) — put it before `.bv-list__main`.

## The consumer provides
Rows, selection state (`aria-selected` or `is-selected`), keyboard/gamepad navigation (up/down moves, Enter opens), and the detail pane the selected row opens beside the list.

## Rules
- Selection is marked by the brass diamond and a warm wash — never a coloured left border.
- Titles are single-line and truncate; put detail in `__meta` (italic) and the detail pane.
- Menu items: one or two words, `is-active` on the focused one, the default action first.
