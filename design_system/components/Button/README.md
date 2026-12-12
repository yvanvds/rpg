# Button

A machined brass plate that presses down 2px when clicked; the iron, danger and ghost variants cover every other action weight.

## Variants
| class | use |
|---|---|
| `bv-btn` | The primary action — one per window or dialog. Brass plate, `on-brass` text. |
| `bv-btn bv-btn--iron` | Secondary actions (Compare, Sort, Back). Iron plate, `accent-text`. |
| `bv-btn bv-btn--danger` | Destructive actions (Destroy, Abandon). Always behind a confirmation Window. |
| `bv-btn bv-btn--ghost` | Cancel and tertiary actions. |
| `bv-btn--sm` / `bv-btn--lg` | 32px in dense toolbars; 48px on the main menu and death screen. |
| `bv-iconbtn` | Round brass knob for a single glyph (close, settings). Needs `aria-label`. |

## Markup
```html
<button class="bv-btn">Equip</button>
<button class="bv-btn bv-btn--sm">{BrassVellum.icon('plus')}Add</button>
<button class="bv-iconbtn" aria-label="Close">{BrassVellum.icon('close')}</button>
```

## Rules
- Labels are verbs in sentence case in markup ("Equip", "Learn spell"); CSS sets them in uppercase Cinzel.
- Disabled buttons stay visible and say why nearby ("Requires level 18"); never hide an action the player will want later.
- Use a real `<button>` (or `<a class="bv-btn">` for navigation). Gamepad focus uses the same `:focus-visible` ring (`aether-400`).
