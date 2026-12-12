# Tooltip

The item and ability card that appears on hover or focus: rarity-coloured name, type line, stats, flavour text and value, with brass corner brackets.

## Markup
```html
<div class="bv-tooltip bv-cornered" role="tooltip" data-rarity="epic" id="tip-halberd">
  <h3 class="bv-tooltip__name">Gearheart Halberd</h3>
  <p class="bv-tooltip__type">Two-handed polearm · Epic</p>
  <div class="bv-divider" role="separator">…</div>
  <dl class="bv-stats">
    <div><dt>Damage</dt><dd>42–57</dd></div>
    <div><dt>Strength</dt><dd class="is-up">+6</dd></div>
  </dl>
  <p class="bv-tooltip__flavor">“…”</p>
  <div class="bv-tooltip__footer"><span>Requires level 18</span><span class="bv-coin">240</span></div>
</div>
```
Link the trigger with `aria-describedby="tip-halberd"`.

## The consumer provides
Positioning (beside the slot, flipped to stay on screen, never covering the cursor), show delay (~250ms on hover, immediate on focus), the comparison tooltip when an item is equipped.

## Rules
- The type line always names the rarity in words.
- Bonuses carry a `+` and `is-up`; penalties a `−` (U+2212) and `is-down`. Colour supports the sign, never replaces it.
- Flavour text: one or two sentences, in quotes, in-world voice. No mechanics in flavour text.
- Max width 300px; if a tooltip needs more, the item needs a detail Window.
