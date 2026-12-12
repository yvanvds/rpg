# Parchment

Aged vellum for anything the character reads in-world: quest pages, letters, books, notes, bounties and the map legend.

## Markup
```html
<article class="bv-parchment">
  <h3 class="bv-parchment__title">The Clockwork Heir</h3>
  <p class="bv-parchment__meta">Given by Mirela Voss</p>
  <p class="bv-dropcap">…first paragraph…</p>
  <ul class="bv-objectives">
    <li class="is-done">Recover the escapement</li>
    <li>Deliver it to the Guildhall</li>
  </ul>
  <div class="bv-seal" aria-hidden="true"></div>   <!-- letters and official orders only -->
</article>
```
Usually placed inside a Window body (the quest log's detail pane) or alone over the scrim when the player reads a found letter.

## Rules
- Text on parchment is `vellum-ink`; secondary text `vellum-ink-muted`; never the dark-surface `ink` tokens.
- `bv-dropcap` only on the first paragraph of letters and books, never in the quest log's lists.
- Completed objectives are struck through in `wax-red` AND crossed in their box, so they read without colour.
- No buttons on parchment; actions live in the surrounding Window footer.
