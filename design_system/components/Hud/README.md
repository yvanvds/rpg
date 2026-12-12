# Hud

How the always-on pieces sit on screen during play: portrait and vitals top-left, mechanical dials top-right, the hotbar bottom-centre in a framed panel, world prompts centred.

## Layout
| zone | contents |
|---|---|
| Top-left, `space-6` from the edges | Scaled porthole portrait + `bv-hud__vitals` (health, aether, stamina bars). |
| Top-right | Minimap (porthole frame) and at most two `bv-dial--sm`. Toasts stack below. |
| Bottom-centre | `bv-panel bv-hotbar` of `bv-slot`s with keycaps; XP bar (`bv-bar--xp bv-bar--compact`) directly above it. |
| Centre, below the crosshair | One `bv-keyhint` world prompt at a time. |
| Bottom-centre, over the hotbar | Dialogue panel during conversations (hide the hotbar). |

## Markup
Wrap the HUD in `<div class="bv bv-hud">` positioned over the game canvas with `pointer-events:none`, and give interactive pieces `pointer-events:auto`.

## Rules
- The HUD never uses Window frames; only the hotbar gets a `bv-panel`.
- Keep the centre third of the screen clear except for the world prompt.
- Fade the HUD to 40% opacity after ~6s without combat or input changes; bring it back instantly on damage.
