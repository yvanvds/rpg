# Window

The framed container for every non-HUD screen: a brass frame around a dark wood body, with an iron title bar, a close knob and an optional footer.

## Use it for
Inventory, character sheet, quest log, map, settings, shops, confirmations. Every screen the player opens is a Window; do not invent other frames.

## Markup
```html
<section class="bv-panel bv-window" aria-labelledby="inv-title">
  <header class="bv-window__titlebar">
    <h2 class="bv-window__title" id="inv-title">Inventory</h2>
    <button class="bv-iconbtn" aria-label="Close">…close glyph…</button>
  </header>
  <div class="bv-window__body">…</div>
  <footer class="bv-window__footer">…buttons, right-aligned…</footer>
</section>
```
- `bv-panel` supplies the material (brass frame, wood grain, drop shadow); `bv-window` the layout.
- Put `bv-tabs` directly after the title bar, before the body, when the window has sections.
- Modal: wrap in `<div class="bv-scrim">` and add `bv-window--modal`; trap focus and close on Escape.

## The consumer provides
Title text (title case, ≤ 3 words), body content, footer actions, open/close and focus handling, position (centre for modals; non-modal windows open at a remembered position).

## Rules
- One primary action per footer, on the right; the safe action sits left of it as `bv-btn--ghost` or `bv-btn--iron`.
- Never nest windows. A second window opens beside or over the first.
- The close knob is always the last element in the title bar and always closes without side effects.
- Body padding is `space-5`; do not remove it to go edge-to-edge except for maps and full-bleed art.
