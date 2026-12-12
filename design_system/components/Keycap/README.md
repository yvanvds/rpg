# Keycap

A typewriter-style key — dark face in a brass ring — for input prompts and hotkey labels.

## Markup
```html
<kbd class="bv-key">E</kbd>
<span class="bv-keyhint"><kbd class="bv-key">E</kbd>Interact</span>
```
`bv-keyhint` pairs keys with an action label; use it for world prompts ("E Interact" over a door) and window footers.

## Rules
- Show the binding for the active input device: keyboard names (`E`, `Shift`, `Esc`) or gamepad names (`A`, `LB`, `RT`). Swap them live when the device changes.
- Action labels are one or two words, verbs first.
