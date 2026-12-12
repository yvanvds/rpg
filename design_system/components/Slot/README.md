# Slot

A recessed well that holds one item or ability: inventory grids, equipment, hotbars, shop and loot lists.

## Markup
```html
<button class="bv-slot" data-rarity="rare" aria-label="Duelist's sabre">
  <img src="items/sabre.png" alt="">
  <span class="bv-slot__count">12</span>            <!-- stacks only -->
  <kbd class="bv-key bv-slot__key">1</kbd>          <!-- hotbar only -->
  <span class="bv-slot__cooldown" style="--cd:.6">4</span>  <!-- while cooling down -->
</button>
<div class="bv-slot bv-slot--empty"></div>
```
- `data-rarity` = `common | uncommon | rare | epic | legendary` sets the edge colour and inner glow (common keeps the iron edge).
- `--cd` is the fraction of cooldown remaining (0..1); `BrassVellum.setCooldown(slot, fraction, label)` adds, updates and removes the overlay.
- Lay grids out with `<div class="bv-grid" style="--cols:8">`; slots are 56px (`bv-slot--lg`: 72px for hotbars and equipment).
- Selection: `is-selected` or `aria-pressed="true"` (brass outline).

## The consumer provides
The item art (a square PNG/WebP, transparent background, painted — see the README's Iconography), count, rarity, accessible name, and the tooltip on hover/focus.

## Rules
- Every filled slot gets a Tooltip on hover and on keyboard/gamepad focus.
- Rarity is shown by edge colour AND named in the tooltip's type line — never colour alone.
- Empty slots stay visible so the grid keeps its shape; equipment slots may show a faint silhouette of what belongs there inside `bv-slot--empty`.
