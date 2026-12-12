# Field

Form controls set into recessed iron-bordered wells: text input, select, range slider, checkbox and lever toggle, each with a Cinzel label.

## Markup
```html
<label class="bv-field">
  <span class="bv-label">Character name</span>
  <input class="bv-input">
  <span class="bv-hint">Shown to other players.</span>
</label>

<select class="bv-select">…</select>
<textarea class="bv-input"></textarea>
<input class="bv-range" type="range" min="0" max="100" value="70">   <!-- BrassVellum.bindRange(el) fills the track -->

<label class="bv-check"><input type="checkbox"><span class="bv-check__box">{icon('check')}</span>Subtitles</label>
<label class="bv-toggle"><input type="checkbox"><span class="bv-toggle__track"></span>Auto-loot</label>
```

## States
- Error: `aria-invalid="true"` on the control and `is-error` on `.bv-field`; the hint turns `danger-text` and says how to fix it.
- Disabled: the native `disabled` attribute.
- Focus: brass border plus the `aether-400` focus ring.

## Rules
- Checkbox for options applied on Save; toggle for settings that apply immediately.
- Every control has a visible label; placeholders are examples, not labels.
- Settings screens: one column, labels above controls, `space-4` between fields.
