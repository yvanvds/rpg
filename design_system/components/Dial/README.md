# Dial

A brass-bezelled pressure gauge with a vellum face, a copper value arc and a wax-red needle — the system's main steampunk element.

## Use it for
Mechanical resources only: steam pressure, boiler heat, clockwork charge, an airship's altitude. Organic resources (health, mana, stamina) use Bar.

## Markup
```html
<div class="bv-dial" style="--value:.62">
  <div class="bv-dial__face" role="meter" aria-label="Steam pressure" aria-valuemin="0" aria-valuemax="100" aria-valuenow="62">
    <div class="bv-dial__needle"></div><div class="bv-dial__hub"></div>
    <div class="bv-dial__value">62%</div>
  </div>
  <div class="bv-dial__label">Steam</div>
</div>
```
`--value` runs 0..1 across a 270° sweep. Update with `BrassVellum.setValue(dialEl, current, max)`; the needle swings with a slight overshoot.

## Modifiers
- `bv-dial--danger`: red arc, for a value the player must bring down.
- `bv-dial--sm`: 72px, hides the number — keep the label.

## Rules
- At most two dials on screen at once; they are ornaments with meaning, not a dashboard.
- Always pair with a label word; the needle position alone is not enough.
