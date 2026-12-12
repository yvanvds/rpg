# Toast

A short notification that slides in at the top right: items acquired, quest updates, level-ups, warnings.

## Markup
```html
<div class="bv-toasts">                      <!-- fixed container, top right -->
  <div class="bv-toast bv-cornered" role="status" data-rarity="legendary">
    <div class="bv-toast__icon"><img src="items/escapement.png" alt=""></div>
    <div>
      <div class="bv-toast__eyebrow">Item acquired</div>
      <div class="bv-toast__title">Sunforged Escapement</div>
      <div class="bv-toast__body">Optional one-line detail</div>
    </div>
  </div>
</div>
```
- Loot: `data-rarity` colours the title. Warnings: `data-kind="warning"`; failures: `data-kind="danger"`.

## The consumer provides
Queueing (max 3 visible, newest on top), timing (4s, 6s for legendary loot, pause on hover), and dismissal.

## Rules
- Eyebrow says what happened ("Quest updated"), title says what it happened to. No sentences longer than one line.
- Never put actions in a toast; anything the player must decide is a Window.
