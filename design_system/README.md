Brass & Vellum is the interface of a realistic high-fantasy RPG with a restrained steampunk thread. Every window, bar and button should feel like a physical object in the world — cast brass, dark iron, oiled wood, aged vellum, glass — lit from above. It is never cartoonish: no bright flat fills, no bouncy rounded shapes, no emoji.

## How to build with this system

- Load, in order: `project/tokens.css`, `project/components/bundle.css`, `project/components/bundle.js`. The stylesheet pulls Cinzel and EB Garamond from Google Fonts; bundle a local copy for offline builds.
- Put `class="bv"` on the UI root. All component classes are prefixed `bv-` and follow BEM (`bv-window__title`, `bv-btn--iron`).
- Build every screen from the components in this system. Each component's README gives the exact markup; copy it, don't restyle it.
- Never write a hex value, font size or shadow in game UI code. Use the tokens (`var(--brass-300)`, `var(--space-5)`) or a component class. If something is missing, add a token to `tokens.json` first.
- A new component is assembled from the existing materials: `bv-panel` (framed wood panel), brass plate (`--bv-brass-plate` + `shadow-bevel`), iron plate (`--bv-iron`), recessed well (`bv-well` / `shadow-inset`), glass (`--bv-glass`), vellum (`bv-parchment`). Give it a `bv-` class, a preview and a README here.
- `window.BrassVellum` has small helpers: `mountAll(root)`, `setValue(el, current, max)` for bars and dials, `setCooldown(slot, fraction, label)`, `tabs(listEl)`, `bindRange(input)`, `icon(name)` for interface glyphs and `item(name)` for placeholder item art. In component READMEs, `{icon('close')}` means "insert `BrassVellum.icon('close')` here".
- Not a web UI? Treat `tokens.json` as the source of truth and map it into the engine's theme (for example a Godot `Theme` resource: colours, fonts, StyleBoxes rebuilt from the same materials). Keep the token names.

## Principles

1. **Materials, not colours.** Pick the material first: brass for things you press or that are important, iron for secondary controls and title bars, dark wood (`surface-100`) for window bodies, wells (`surface-well`) for things that hold items or input, vellum for anything the character reads in-world.
2. **Light from above.** Highlights on top edges (`brass-100`, `shadow-bevel`), shadows below. Pressed things move down 1–2px. Never invert this.
3. **Steampunk is seasoning.** Brass, rivets, dials and gears appear as ornament on the high-fantasy base. At most one mechanical motif per window; dials only for mechanical resources.
4. **The world stays visible.** Windows float over a dimmed world (`scrim`) or sit at the edges; the HUD keeps the centre third of the screen clear.
5. **Readable before beautiful.** Text keeps 4.5:1 on its ground; status and rarity are always named in words, never by colour alone.

## Colour

- Grounds, darkest to lightest: `surface-0` (world vignette), `surface-well` (recesses), `surface-100` (window bodies), `surface-200` (title bars, tabs), `surface-300` (hover and selected rows).
- Text on dark grounds: `ink` for primary text and numbers, `ink-muted` for labels and secondary text, `ink-faint` only for placeholders and already-seen options. `accent-text` (lit brass) for window titles, selected tabs and highlighted words.
- Text on brass plates is always `on-brass`. Text on vellum is `vellum-ink` / `vellum-ink-muted`; `wax-red` only for drop caps, seals and strike-throughs.
- Metals: `brass-100…900` is the identity; `copper-500` and `verdigris-500` are accents used once or twice per screen; `iron-300…700` for secondary metal and control borders (`iron-300` is the only border light enough for 3:1 on dark wells).
- Resources: health red, mana (aether) blue, stamina green, experience gold — each a `-300` top tone and `-500` body for the glass tube.
- Rarity: `rarity-common`, `-uncommon`, `-rare`, `-epic`, `-legendary` colour item names and slot edges, and the rarity word always appears in the tooltip's type line.
- Feedback text: `success-text` with a `+` sign, `danger-text` with a `−` sign, `warning-text` for skill-check tags. Health red and stamina green never appear without their labels.
- `aether-400` is reserved for the keyboard/gamepad focus ring and genuinely magical highlights.

## Typography

- Two faces. **Cinzel** (`--font-display`), a Roman inscriptional capital, for titles, labels, buttons, tabs and nameplates. **EB Garamond** (`--font-body`) for everything you read: dialogue, descriptions, numbers.
- Styles: `title-xl` main menu and chapter cards; `title-lg` full-screen window headings; `title-md` window titles and item names; `label` for buttons, tabs and field labels; `body-lg` NPC dialogue and books; `body` default UI text; `body-sm` stats and metadata; `flavor` italic flavour text and type lines; `caption` the smallest text (13px floor).
- Write sentence case in markup; Cinzel labels are uppercased and tracked by CSS. Numbers use lining, tabular figures (`font-variant-numeric: lining-nums tabular-nums`).
- Copy is terse and in-world. Buttons are verbs ("Equip", "Learn spell"). System messages explain what happened and what to do ("Your pack is too heavy — drop or sell items to move freely."). No exclamation marks except in an NPC's own voice. No emoji anywhere.

## Spacing and layout

- 4px base: `space-1` 4 · `space-2` 8 · `space-3` 12 · `space-4` 16 · `space-5` 24 · `space-6` 32 · `space-7` 48.
- Window bodies `space-5`; tooltips and toasts `space-4`; slots sit `space-1` apart in grids; HUD elements `space-6` from the screen edge.
- Design at 1920×1080 and scale the UI root uniformly with resolution (plus a player UI-scale setting from 80% to 150%); never reflow game windows like web pages.

## Shape, borders and shadows

- Radii are small and machined: `radius-1` (2px) controls and slots, `radius-2` (4px) windows and tooltips, `radius-3` only for the large dialogue panel, `radius-0` for vellum, `radius-pill` for tubes, keycaps and toggles, `radius-round` for portholes, dials and rivets.
- Frames are `stroke-frame` (4px) brass on panels; everything else uses `stroke-hair` (1px).
- `shadow-drop` on anything floating over the world, `shadow-inset` on every recess, `shadow-bevel` on every raised plate, `glow-aether` only for magic.
- Wood grain and fine noise textures (`--bv-grain`, `--bv-grain-wood`) sit on every large surface so nothing looks like flat vector fill.

## States

- Hover: brass brightens slightly (`filter: brightness(1.08)`) or a row takes `surface-300`.
- Pressed: moves down 1–2px and its bevel turns into an inset shadow.
- Focus (keyboard and gamepad): 2px solid `aether-400` outline at 2px offset, on every interactive element. Never remove it.
- Selected: brass outline (slots), brass diamond plus warm wash (lists), brass top edge (tabs). Never a coloured left border.
- Disabled: desaturated and darkened, still visible, with the reason nearby.

## Motion

- Short and weighty: 80–120ms for presses and hovers, 180–320ms for toggles, bars and toasts, about 450ms with a slight overshoot for dial needles (mechanical spring).
- Windows open with a 160ms fade plus 8px rise; they never bounce or zoom.
- Under `prefers-reduced-motion` (and the game's own reduce-motion setting) all motion becomes instant; the thinking dots stop.

## Iconography and art

- Interface glyphs (close, check, chevrons, gear, quill, scroll, map, bag, hourglass) come from `BrassVellum.icon(name)`: 24px grid, 1.75px stroke, round caps, `currentColor`. Add new glyphs in the same style to `bundle.js`.
- Item and ability icons are painted, realistic rasters: square PNG or WebP at 128px (shown at 44–60px), lit from the top left, transparent background, slight dark rim so they read on `surface-well`. No outlines, no flat vector cartoons.
- `BrassVellum.item(name)` placeholders (potion, mana, blade, gear, scroll, gem, coin, bust) exist only so previews and prototypes have something in their slots; replace them with real art.
- Portraits are painted busts, at least 264×264, on a dark background, framed in the porthole.
- This system has no logo yet; the game title is set in `title-xl` Cinzel until one exists.
