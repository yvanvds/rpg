# Bar

A glass tube gauge for health, mana (aether), stamina and experience, with the label and numbers above the tube rather than on it.

## Markup
```html
<div class="bv-bar bv-bar--health" style="--value:.72">
  <div class="bv-bar__label"><span>Health</span><span class="bv-bar__num">72 / 100</span></div>
  <div class="bv-bar__track" role="meter" aria-label="Health" aria-valuemin="0" aria-valuemax="100" aria-valuenow="72">
    <div class="bv-bar__fill"></div>
  </div>
</div>
```
Update with `BrassVellum.setValue(barEl, current, max)` — sets `--value`, the number and the ARIA values. The fill animates its width.

## Modifiers
- Colour: `bv-bar--health` (default), `--mana`, `--stamina`, `--xp`. Each uses the matching `*-300`/`*-500` token pair.
- `bv-bar--segmented`: ten notches, for resources counted in whole units.
- `bv-bar--compact`: 10px tube, no label — enemy nameplates and party frames. Keep the numbers available in a tooltip.

## Rules
- Numbers always sit in the label row, never on the fill: that keeps text on `surface` grounds at full contrast whatever the fill colour.
- Colour is never the only cue: every bar has a word label (or, compact, an accessible name).
- Don't add new bar colours; a new resource reuses `--xp` (gold) or gets new tokens first.
