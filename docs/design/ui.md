# UI

The interface: the design system in Godot, the components and the screens.

The interface follows the **Brass & Vellum** design system in
[`design_system/`](../../design_system/README.md): cast brass, dark iron, oiled
wood, wells and vellum, lit from above, set in Cinzel and EB Garamond. Its
README holds the principles, colours, type, spacing, shapes, states and
motion; its components are written for HTML and CSS and are the reference
for how each screen should look. The owner chose this "realistic high
fantasy" look for the UI, which the 3D world's move to
[painterly stylised realism](art-direction.md) now brings closer.

- **Tokens are the source of truth.** `design_system/tokens.json` is mapped
  into Godot by [`tools/build_ui_theme.gd`](../../tools/build_ui_theme.gd)
  (logic in `scripts/ui/ui_theme_builder.gd`), which writes three things:
  - `scripts/ui/ui_tokens.gd`: `UiTokens`, one constant per token, named
    after it (`surface-100` → `SURFACE_100`, `space-5` → `SPACE_5`;
    references such as `accent-text` → `BRASS_300` stay references). A
    radius in % is a fraction of the box. It also names the theme's type
    variations (`TYPE_TITLE_XL`, `TYPE_IRON_BUTTON`…).
  - `ui/theme/brass_vellum.tres`: the project's default theme
    (`gui/theme/custom`).
  - `assets/ui/icons/*.svg`: the interface glyphs, from
    `design_system/components/bundle.js`.

  After changing a token, rerun the tool, import, and commit its output. The
  same tokens always give byte-identical files, and tests fail when the
  committed files are out of date. `design_system/` has a `.gdignore`, so
  Godot doesn't import its JSON, HTML or CSS; the tool reads the files
  directly.
- **Type** comes from the vendored variable fonts in `assets/fonts/` (SIL
  OFL), never from the web. Each type style is a Label type variation named
  after its token: `TitleXL`, `TitleLG`, `TitleMD`, `UiLabel`, `BodyLG`,
  `Body` (the default font), `BodySm`, `Flavor` (italic) and `Caption`. They
  use the token size, weight, letter spacing (rounded to whole pixels) and
  line height (as `line_spacing`). EB Garamond uses lining, tabular figures;
  Cinzel has neither. Godot themes can't change case, so a `UiLabel` Label
  sets `uppercase = true` and button text is written in capitals. Cinzel
  draws lower case as small capitals otherwise.
- **Materials are StyleBoxes rebuilt from the tokens.** `BvStyleBox`
  (`scripts/ui/bv_style_box.gd`) draws the layers of `bundle.css`: drop
  shadow, a gradient body lit from above, fine-noise and wood-grain textures,
  inset shadows, bevel lines, a border or the 145° brass frame, and the
  selected-row diamond. The grain textures are procedural `NoiseTexture2D`s
  stored in the theme. The theme provides:
  - panels (`PanelContainer`, `Panel`): brass frame, dark wood, drop shadow;
  - buttons: the brass plate (`Button`), `IronButton` and `GhostButton`, each
    with normal, hover (brighter), pressed (moves down 2 px, the bevel
    becomes an inset shadow), disabled (desaturated and darker) and focus
    styles;
  - wells: `LineEdit`, `TextEdit` and the `Well` PanelContainer variation;
  - range sliders (`HSlider`, #38, `.bv-range`): an 8 px pill track in a
    bordered well, filled with `brass-500` up to the value, and a 20 px
    brass knob lit at 35% 30% with its shadow, an SVG (`DPITexture`)
    written from the tokens for its normal, hover and disabled states;
  - selects (`OptionButton`, #214, `.bv-select`): a 40 px well with the
    value and a brass chevron, its popup marking the value in use with a
    brass dot; and lever toggles (`CheckButton`, `.bv-toggle`): a 46 × 24 px
    track, verdigris when on, with an 18 px brass knob, SVGs written from
    the tokens like the slider's knob;
  - list rows: `ListRow`, a toggle Button (hover `surface-300`; selected = a
    brass diamond and a warm wash, never a coloured border) in a
    `ListColumn` VBox, plus `ItemList` and `PopupMenu`;
  - scroll bars, tooltips (`TooltipPanel`, `TooltipLabel`), separators, and
    `space-3` gaps in box, flow and grid containers.

  The focus ring (2 px `aether-400`, 2 px out) is on every interactive
  control. Existing screens get this look from the default theme. Each one
  is reworked onto the components in its own issue.
- **Glyphs** (`UiGlyphs`) are white 24 px line icons, tinted with a token
  colour when shown (`self_modulate`, or a Button's theme icon colours).
- **Components** (`scripts/ui/components/`, each with a scene in
  `scenes/ui/components/`) are the building blocks every screen is
  assembled from. They are ports of `design_system/components/`, and like
  the screens they take every look from theme variations
  (`UiTokens.TYPE_*`, written by the theme builder), never from overrides.
  Their children are built in code, so `BvWindow.new()` and an instanced
  scene are the same.
  - `BvWindow`: the brass-framed window. An iron title bar with rivets, the
    title (`title-md`, accent text, title case, at most 3 words) and the
    round brass close knob, always last. Optional `BvTabs` under the title
    bar, the `body` (`space-5`) and an optional footer (`set_actions`: the
    safe action as a ghost or iron button, then the primary brass one, last,
    on the right). `open()` fades it in with the 8 px rise (instant with
    reduced motion). The knob and Esc close it with no side effects and
    emit `closed` once. `set_footer_note` puts a note (a slot count, a
    reason) on the left of the footer. A modal window is centred over a `scrim` that takes
    the world's clicks, Tab and Shift+Tab go round inside it, and focus that
    leaves comes back. A non-modal window closes on Esc when the focus is
    inside it.
  - `BvKeycap` and `BvKeyhint`: a typewriter key ("E", "Esc", "LB"), and
    keys plus a one- or two-word action ("E  Talk").
  - `BvSlot`: a 56 px well (72 px `large`) with the item's icon, a count
    for stacks, and the rarity's edge and inner glow (common keeps the iron
    edge). `selected` draws the brass outline, with the focus ring kept on
    top. With no icon it is the empty variant: no icon, a darker edge.
    `set_item` shows an `Item` with its tinted icon and its rarity.
    `BvGrid` lays slots out in columns, `space-1` apart.
  - `BvTooltip`: the item card. The name is in its rarity's colour, and the
    type line always names the rarity in words ("Amulet · Uncommon").
    Stats get `+` (`StatUp`) and `−`, U+2212 (`StatDown`), details (tier,
    a material's properties) are `body-sm`, flavour text goes in quotes,
    and there is a footer. `set_game_item` fills it from an `Item`. Brass corner brackets, at most
    300 px wide. `bind(control, fill)` shows it about 250 ms after the
    mouse enters and at once on focus, beside the control, flipped to stay
    on screen and never over the cursor (`placement`).
  - `BvToasts`: the top-right stack. Each toast has an icon, an eyebrow, a
    title and an optional body. Loot gets its rarity's edge and title
    colour, and warnings and failures their own title colour. At most 3
    show, newest on top. A toast slides in and stays 4 s (6 s for legendary
    loot, paused while the mouse is on it), then fades. Toasts never hold
    actions.
  - `BvDivider`: a brass hairline with a centre diamond, or `plain`. On a
    `BvParchment` it turns ink-brown with a wax-red diamond by itself.
  - `BvParchment`: the vellum page, with a title, meta, text, objectives
    (`BvObjective`: a done one is struck through in `wax-red` **and**
    crossed in its box), content after the objectives (`add_footer`: the
    quest log's reward line) and an optional wax seal. No buttons on
    parchment.
  - `BvList`: selectable rows (`BvListRow`: title, italic meta, aside, an
    optional leading 40 px slot, `set_item_slot` for an `Item`; a
    `title_rarity` puts the title in that rarity's colour,
    `ListTitle<Rarity>`). Up and down move the selection, Enter
    (or a double click) emits `activated`, and the selected row has the
    warm wash, a lit title and a brass diamond node. `BvMenu` is the
    centred stack of large Cinzel items for the main and pause menus. The
    focused item is lit, with a diamond on each side, and the mouse moves
    the focus, so one item is active. Up and down go round the items that
    can be chosen; a disabled one can't take the focus.
  - `BvField` (#214): a form control with its label above it (`UiLabel`) and
    an optional hint below it (`Caption`): `create_text` (#422), `create_area` (several lines, #534), `create_select`, `create_range`
    (with its value beside the slider) or `create_toggle` (which holds its
    label itself). `value` is what it holds; `changed` tells when the player
    changes it, not when a script does.
  - `BvTabs`: folder tabs (2–6, optionally with a count) that show one
    panel at a time. The selected tab has a brass top edge and joins the
    body. Left and right (wrapping) and Home and End switch tabs.

  The materials they need are new layers of `BvStyleBox`: radial gradients
  (slot faces, the knob, keycaps, vellum, the seal), rivets, corner
  brackets, outer rings, edge lines, square-bottomed corners and mirrored
  diamonds. Each focusable piece shows the `aether-400` focus ring.
  - The Dialogue's parts (see [Conversation](conversation.md)): the `Dialogue`
    panel (the framed panel with `radius-3` corners), `BvPorthole` (a
    132 px portrait cut to a circle in a 10 px bezel of the brass frame's
    gradient, eight rivets and a gloss, all from theme textures), the
    `Nameplate` (a small brass plate: `NameplateName` in `label`,
    `NameplateRole` in italics, both on brass), `BvThinking` (three
    accent dots that pulse one after the other, named in words for
    assistive tech, still with reduced motion), and the small (32 px)
    `SmallButton` and `SmallIronButton`.

  The danger button, the lg button size, the Bar, Dial and Hud components
  and the Field's checkbox and error state are still to come.
- **HUD** (`scenes/ui/hud.tscn`, `Hud`, in the player scene), following
  `design_system/components/Hud`: no Window frames, and the centre third of
  the screen kept clear except for the world prompt.
  - The **world prompt** is one `BvKeyhint` centred below the middle of the
    screen: the interact key and the interactable's verb, one or two words
    ("E  Talk"), with its name in a small outlined line under it
    (`PromptName`).
  - **Toasts** are a `BvToasts` stack at the top right, on a canvas layer
    above the windows. Each says what happened in the eyebrow and what it
    happened to in the title, in a terse, in-world voice with no
    exclamation marks or emoji. "Item acquired" (the icon, the name in its
    rarity's colour, a count above one) comes from the pack's
    `Inventory.added` signal, so gathering, `give_item`, crafting and quest
    rewards are all told; a quiet add (a craft putting materials back) and
    loading a save are not. "Quest accepted", "Quest updated" (with the
    objective done) and "Quest completed" come from the `QuestLog`'s
    signals. `Player.show_message` is a toast too ("Pack full", "Game
    saved", "Saving is off"); warnings and failures get their title
    colours. They fade per the motion rules.
  - The **caption** (`Hud.say`, #462), low in the middle, says what somebody calls
    out who is not in a talk with the player, with their name over it, as the
    [burning bush](npcs.md#the-burning-bush) does. It shows whether the player looks at
    them or not, stays for as long as it takes to read (3 s at least), and
    makes way for a talk.

  Health, aether and stamina bars, dials, the hotbar, the minimap and the
  pause menu are still to come.

![HUD: the world prompt at Marta, with her nameplate](../images/ui_hud_prompt.jpg)

![HUD: an "Item acquired" toast after gathering a glowcap](../images/ui_hud_toast.jpg)

- **Scaling**: the UI is laid out at 1920×1080 and stretched uniformly to
  the window (stretch mode `canvas_items`, aspect `expand`), so windows never
  reflow. The window opens at 1280×720. The `rpg/ui/scale` setting (0.8 to
  1.5, default 1.0) multiplies the scale. The `UiSettings` autoload applies
  it at start and whenever settings change. The player sets it, and reduce
  motion, on the Interface tab of the [settings window](settings.md).
- **Motion**: `UiMotion` has the standard timings: 100 ms for presses and
  hovers, 240 ms for toggles and toasts, and a 160 ms fade plus 8 px rise
  when a window opens. There's no bounce. With `rpg/ui/reduce_motion` on,
  all motion is instant.
- **No raw values in UI code**: UI scripts and scenes use the theme and
  `UiTokens`, never a colour literal or a colour or font-size override
  (`tests/test_ui_lint.gd`, see [`CLAUDE.md`](../../CLAUDE.md#ui)). The lint
  scans every script and scene under `scenes/ui/`, `scripts/ui/`,
  `scenes/debug/` and `scripts/debug/`, plus the few UI files that live
  elsewhere (the player and NPC scenes for the HUD and nameplates, the
  portrait, the rarity colours). Its exceptions are listed with a reason:
  the theme machinery (`UiTokens`, the theme builder, `BvStyleBox`) and the
  debug tools that are not game UI (the 3D asset showcase and player test
  stages, the NPC chat debug tool).

[`scenes/debug/ui_showcase.tscn`](../../scenes/debug/ui_showcase.tscn) shows
every type style, button variant and state, the fields, a list, panels,
wells, a tooltip card and the glyphs, all drawn by the theme. It is the
visual check against the HTML previews in `design_system/components/`:

![UI showcase](../images/ui_showcase.jpg)

Page Down turns to its second page, every component with example content
(run the scene with `-- --page=components` to start there):

![UI components](../images/ui_components.jpg)
