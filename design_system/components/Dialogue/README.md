# Dialogue

The conversation panel for NPCs: a riveted porthole portrait, a brass nameplate, the NPC's line, numbered choices and a free-text field for talking to AI-driven characters.

## Markup
```html
<section class="bv-panel bv-dialogue" aria-label="Conversation with Mirela Voss">
  <div class="bv-porthole"><div class="bv-portrait"><img src="npc/mirela.webp" alt=""></div></div>
  <div class="bv-dialogue__main">
    <div class="bv-nameplate">Mirela Voss <span class="bv-nameplate__role">clockwright</span></div>
    <p class="bv-dialogue__text" aria-live="polite">…</p>
    <ol class="bv-choices">
      <li><button class="bv-choice"><kbd class="bv-key">1</kbd><span>Who built it?</span></button></li>
      <li><button class="bv-choice"><kbd class="bv-key">2</kbd><span class="bv-choice__tag">Persuade</span><span>…</span></button></li>
    </ol>
    <form class="bv-dialogue__ask"><input class="bv-input" aria-label="Say something" placeholder="Or say something in your own words…"><button class="bv-btn bv-btn--sm">Speak</button></form>
  </div>
</section>
```

## States
- **NPC thinking** (AI response pending): replace the text with `<span class="bv-thinking" role="status" aria-label="Mirela is thinking"><i></i><i></i><i></i></span>`; disable the choices and the field.
- **Streaming text**: append to `.bv-dialogue__text` as tokens arrive; keep `aria-live="polite"`.
- `is-active` marks the choice under keyboard/gamepad focus; `is-seen` greys a choice already asked (`ink-faint`).
- Skill checks and exits use `bv-choice__tag` ("Persuade", "Intimidate", `--end` for "Leave").

## The consumer provides
Portrait art (square, 264px+, painted bust on a dark background), NPC name and role, the line, choice list, number-key handling, and what happens on submit.

## Rules
- Dock the panel at the bottom centre of the screen, max width 960px; the world stays visible above it.
- One NPC line at a time; earlier lines go to a scrollable history window, not into this panel.
- The free-text field is optional per NPC; hide it for scripted characters.
