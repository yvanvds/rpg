# Design

This is the source of truth for what this project is building. Design decisions
are recorded here; when a decision changes, update this document in the same
change that implements it. Questions that are not yet settled are listed under
[Open questions](#open-questions) and must not be treated as decided.

## Vision

- A **personal-experiment 3D RPG** in Godot, built to goof around in during the
  evening. It is not commercial and not meant to be polished. Others may pick it
  up, but that is secondary.
- Focus: **exploration, crafting and questing**. Fighting can happen, but the
  world is *not* filled with enemies.
- Theme: **high fantasy first, steampunk second**. Steampunk is an accent: gnome
  tinkerers, brass gadgets, smokestacks.
- Tone: **deliberately mixed**, with whimsical and grounded side by side. For
  example, eccentric inventors bickering over patents live in the same village
  as a quiet story about forest spirits leaving as industry arrives.
- The core idea of the experiment: **content is AI-generated**. NPCs make
  decisions and hold conversations by querying an LLM.

## Two AIs

The project uses AI in two distinct roles.

- **Authoring AI** (build time): Claude Code, working in this repo, creates the
  world as data files: the lore bible, places, factions, items, and NPC
  definitions (personality, backstory, secrets, relationships, goals). The owner
  wants Claude to do all the work, world creation included.
- **Runtime AI** (play time): the game queries an LLM during play for NPC
  dialogue, NPC decisions, crafting judgement and memory compaction.

The rich context written by the authoring AI is what keeps the runtime AI's
output grounded in the world.

## Runtime AI providers

- The runtime AI sits behind a **pluggable provider interface**, so the player
  can choose their own AI.
- **The first (and for now only) provider is the local Claude Code CLI**
  (`claude -p`, non-interactive), spawned by the game as a subprocess. Future
  candidates: the Anthropic API, OpenAI-compatible endpoints, Ollama.
- The CLI must be invoked:
  - with **tools disabled**,
  - with a **game-specific system prompt**,
  - **without picking up this repo's project context** (such as `CLAUDE.md`),

  so that the runtime AI only role-plays and never edits files.
- **Model tiering**: a cheap, fast model (e.g. Haiku) for background NPC
  decisions; a stronger model for dialogue.

Constraints:

- A CLI call takes **seconds**.
- Background calls use up the owner's Claude subscription quota.

Therefore runtime AI calls must be:

- **asynchronous**: they never block the game loop;
- **infrequent**;
- spent mainly on NPCs that are **near or relevant to the player**.

### Implementation

- **Interface**: `AiProvider` (`scripts/ai/ai_provider.gd`).
  `await provider.request(system_prompt, message, tier, schema, timeout)`
  returns an `AiResult` (`ok`, `text`, `json`, `error`, `duration_sec`).
  Failures (CLI errors, non-zero exits, timeouts, schema mismatches) come back
  as `ok = false` with a readable error, never as a crash. At most 2 requests
  run at once; the rest are queued. Providers keep running while the scene tree
  is paused.
- **`AI` autoload** (`scripts/ai/ai.gd`) holds the active provider. Project
  settings under `rpg/ai/` pick it (`provider`: `claude_cli` or `fake`), map
  the tiers to CLI model aliases (`models/fast` = `haiku`, `models/smart` =
  `sonnet`), and set the concurrency cap and default timeout.
- Every structured reply is checked against its JSON Schema by the engine
  (`JsonSchemaLite`), even when the provider enforced it already.
- `FakeAiProvider` returns canned or scripted replies, for tests and offline
  play.
- `ClaudeCliProvider` runs one `claude -p` per request, through
  `/bin/sh -c 'cd <sandbox> && exec claude ... </dev/null'`, with
  `--output-format json --model <alias> --system-prompt <text> --tools ""
  --no-session-persistence --strict-mcp-config --setting-sources ""` (and
  `--json-schema` when a schema is given). Never `--bare`: it turns off the
  OAuth login of a Claude subscription. The working dir is
  `user://ai_sandbox/`.
- **Streaming**: a request may pass an `on_partial` callable; a provider that
  can stream calls it with the reply so far while the request runs (callers
  must not depend on it: the fake provider only streams scripted replies
  marked `"stream": true`). For such requests `ClaudeCliProvider` runs the CLI
  with `--output-format stream-json --verbose --include-partial-messages`
  (`rpg/ai/stream`, on by default): with `--json-schema`, the reply arrives as
  a `StructuredOutput` tool call whose JSON input streams in as
  `input_json_delta` events, and the last line is the same `result` envelope
  as `--output-format json`. `NpcBrain.partial_speech` reads the `speech`
  string out of the incomplete JSON. Measured on the smart tier (Sonnet,
  Claude Code 2.1.346): the first words show after about 1.2 s, the whole
  reply after 3–4 s.
- **Isolation findings** (Claude Code 2.1.346):
  - A `CLAUDE.md` in the working dir or any parent is loaded by default, even
    with `--system-prompt`. `--setting-sources ""` stops it. A live test
    (`tests/test_claude_cli_live.gd`) checks this with a canary word.
  - The user-level `~/.claude/CLAUDE.md` is **not verified** yet (issue #19).
    It belongs to the `user` setting source, which `--setting-sources ""`
    excludes.
  - Without stdin redirected from `/dev/null`, `claude -p` waits 3 s for stdin
    on every call.

## AI proposes, engine disposes

This is the core rule of the runtime AI integration.

- The LLM **never mutates game state directly**.
- It returns **structured JSON**, for example `{speech, mood, actions[]}`, where
  actions are things like `give_item`, `offer_quest`, `walk_to` or `refuse`.
- The engine **validates each action** against the real game rules and the
  current state. Only valid actions are applied; invalid ones are dropped.

### NPC turn protocol

`NpcBrain` (`scripts/npc/`) runs one conversation turn: it builds the NPC's
prompts (`NpcPromptBuilder`), asks the provider on the **smart** tier, and
validates the reply. The prompt is built from an NPC id and the
[world data](#world-data): the lore bible, the NPC's village and its named
places (the ids `walk_to` targets), its faction, its own sheet, and its
relationships to the other NPCs and factions, and what it remembers of the
player ([NPC memory](#npc-memory)), plus the recent conversation lines. The
sheet's secrets are in the prompt, marked as guarded: the NPC does not reveal
them readily, but a player who earns its trust or coaxes cleverly may draw
them out.

A system prompt must stay under 12,000 characters
(`NpcPromptBuilder.CHAR_BUDGET`, about 3,000 tokens); a test holds every
authored NPC to it, both with no memory and with its memory filled to every
cap. The budget was 8,000 until the NPC memory came in (#13). Without memory, the
prompts of the four Mossbrook NPCs are 7,000 to 7,400 characters, and the
memory section is bounded by its caps to about 3,850, so a full prompt is at
most about 11,200. 12,000 leaves room for the
sheets to grow a little; the alternative, squeezing the memory into the old
8,000 alongside the sheets, would have left about 600 characters for it,
too little for a summary and a few facts.

**Response schema** (passed to the provider as JSON Schema):

```json
{
  "speech": "string",
  "mood": "neutral | happy | annoyed | angry | sad | afraid | curious",
  "attitude_delta": "number (optional)",
  "actions": [ { "type": "string", "...params": "..." } ]
}
```

`speech`, `mood` and `actions` are required. `attitude_delta` is how much the
exchange changed how the NPC feels about the player; the engine rounds it and
bounds it (see [NPC memory](#npc-memory)), and the prompt asks for a whole
number from -10 to 10. It is a number rather than an integer in the schema so
that a reply with `2.5` is not thrown away whole. An action's params are sibling keys of its
`type`. They are deliberately **not** in the schema: each action's validator
checks its own params, so one bad action is dropped on its own instead of
failing the whole reply.

**Starting actions** (`NpcActionRegistry`; each type registers a validator and
an apply function):

| Type          | Params                                          |
|---------------|-------------------------------------------------|
| `none`        | none                                            |
| `refuse`      | `reason` (string)                               |
| `end_conversation` | none: the NPC will not talk further        |
| `remember`    | `fact` (string, 1–140 characters): a fact about the player to keep for good |
| `walk_to`     | `target` (a named place id)                     |
| `give_item`   | `item_id` (string), `count` (whole number ≥ 1, default 1) |
| `offer_quest` | `quest_id` and/or `description` (string)        |

Validation first checks the params' shape, then asks `NpcWorldHooks` whether
the world allows it (does this place exist, does the NPC own this item). In
the village, `VillageWorldHooks` (from the village's `NpcSpawner`) answers
`walk_to`: the target must be a place the map has a marker for, and an
accepted `walk_to` becomes a goal on the NPC's body (see
[NPCs in the village](#npcs-in-the-village)). The systems behind `give_item`
and `offer_quest` do not exist yet, so those are answered "not supported yet"
and dropped, as is `walk_to` where there is no map (the plain
`NpcWorldHooks`, which the debug chat uses). `end_conversation` changes no
game state: the conversation UI closes when it is accepted. `remember` adds
a core fact to the NPC's memory; it is rejected when the fact is not a
string, is blank or longer than 140 characters, is one the NPC holds
already, or the memory is full (see [NPC memory](#npc-memory)), and where
there is no memory (the debug chat). Unknown action
types are dropped too. Every dropped action is logged with its reason and never applied.

A turn's result is the speech, the mood, the accepted actions and the rejected
actions with their reasons. A provider error, a timeout, a malformed or
off-schema reply, or a blank `speech` never crashes: the turn falls back to a
narration line such as "Fizzwick seems lost in thought."

The debug scene `scenes/debug/npc_chat_debug.tscn` is the CLI bridge proof
(see [First milestone](#first-milestone)): free-text chat with any NPC from
the world data, picked in a dropdown, switchable between the fake and the
Claude CLI provider, with a spinner that keeps turning while a request runs.

## Real-time world, slow brain

- The world runs in **real time**. An NPC's moment-to-moment behaviour is
  ordinary game AI: navmesh movement, schedules, simple behaviours.
- The LLM sets **goals**. It is consulted only at meaningful moments:
  - when the player talks to the NPC;
  - when a notable event happens near the NPC;
  - periodically, roughly once per in-game day.
- During a conversation the world may **slow down or pause** around the player
  to hide latency. Dialogue text may **stream**.
- **Decided: the game clock pauses** while a conversation is open; it is not
  slowed. The rest of the world keeps running: NPCs nearby go on idling and
  wandering about their places, but no schedule moves on, so nobody walks off
  mid-sentence and the player does not lose half an hour to a slow reply. A
  pause is also simpler to reason about than a slowed clock (no hour is ever
  half-crossed during a talk). The clock goes back to how it was (running or
  paused) when the conversation closes.

### NPCs in the village

- **Game clock**: the `GameClock` autoload (`scripts/world/game_clock.gd`)
  keeps the in-game time of day and emits `hour_changed`,
  `time_of_day_changed` and `day_changed`. One in-game day takes 24 real
  minutes by default (`rpg/clock/real_minutes_per_day`); the game starts at
  08:00 (`rpg/clock/start_hour`). Both can be set on the command line, after
  `--`: `godot -- --day-minutes=2 --hour=17.5`. The clock follows
  `Engine.time_scale`.
- **Times of day** (`TimeOfDay`): morning 06:00–12:00, afternoon 12:00–18:00,
  evening 18:00–22:00 and night 22:00–06:00, over midnight. An NPC's
  schedule names a place for each.
- **Sun**: `SunCycle` in the village turns the sun with the clock: it rises in
  the east at 06:00, stands highest in the south at 13:00 and sets in the west
  at 20:00. At night a dim, cool moonlight takes over and the sky, fog and
  ambient light dim.
- **Bodies**: the village's `NpcSpawner` puts one `Npc`
  (`scenes/npc/npc.tscn`, a `CharacterBody3D`) at each NPC's spawn, with the
  KayKit model its sheet names, so each NPC looks different. The models'
  weapons and shields are hidden: villagers go unarmed, which also tells
  Marta from the player (both Knights). The NPC bodies are outside the map's
  areas, so they are not baked into the navigation mesh.
- **Schedules**: an NPC walks (2 m/s) along a navigation path to the place
  its schedule names for the time of day, then stands about there: it waits
  4–10 s, then wanders (1 m/s) to another spot within 2 m of the marker.
  Nothing moves until the navigation mesh is baked. NPCs avoid each other
  with their `NavigationAgent3D`'s avoidance, and the player through a
  `NavigationObstacle3D` on the player; an NPC that makes no headway for a
  few seconds gives up where it is.
- **Goals**: `Npc.set_goal({"type": "walk_to", "place": "<place id>"})`
  overrides the schedule until the NPC gets there; it then stays at that
  place until the time of day changes, when the schedule leads again. An
  unknown place is refused with a reason. This is what the `walk_to` action
  applies.
- **Talking**: each NPC has an `Interactable` with the prompt "Talk to
  <name>". Using it opens the [conversation](#conversation): the NPC stops
  and faces the player until the conversation ends (or the player ends up
  more than 4 m away), then goes back to its schedule.
- **Near the player**: a name label shows over an NPC's head within 10 m of
  the player. `Npc.distance_to_player()` and
  `NpcSpawner.npcs_near_player(radius)` are cheap, for picking the NPCs that
  get LLM time.

![Talking to Marta at the well, the tavern in the evening and the smithy at night](images/village_npcs.jpg)

## Conversation

- The player types **free text** to NPCs. There are no dialogue-option menus.
- **UI**: `Conversation` (`scenes/ui/conversation.tscn`, one per village)
  opens when the player uses an NPC's "Talk to <name>". A panel on the right
  shows the NPC's name and mood, a scrolling transcript and a text input.
  Enter sends; Esc closes. While it is open the player's controls are taken
  (typing does not walk), the mouse is freed, the camera swings 30° round the
  player so the NPC is in view, and the game clock is paused (see
  [Real-time world, slow brain](#real-time-world-slow-brain)).
- **Turn flow**: each message is one `NpcBrain` turn on the smart tier, with
  the NPC's context from the world data. "<name> is thinking…" shows until the
  reply starts; the speech then **streams** into the transcript as it arrives,
  and the NPC plays its talk gesture. The mood is shown when the turn is done.
  Accepted actions are applied through the action registry with the village's
  world hooks; a `walk_to` becomes a goal the NPC walks to once the
  conversation is over. Rejected actions go to the debug console only.
- **Session context**: one brain per open conversation, so each prompt's user
  message carries the last exchanges of this conversation
  (`NpcBrain.history`, 12 lines). Earlier conversations reach the NPC
  through its [memory](#npc-memory), in the system prompt.
- **Ending**: the player closes the panel, or the NPC proposes
  `end_conversation` (its last words show, the input locks, and the panel
  closes by itself after 3 s). The NPC then goes back to its schedule. A
  reply still on its way when the player closes is not shown (its accepted
  actions still happen). Its effect on the NPC's memory is split: the
  player's line is remembered, and so are a `remember` and the attitude
  change, because the NPC did hear what the player said; but the NPC's own
  speech is not, because the player never heard it, and the NPC must not
  later refer to words the player never saw.
- **Failure**: on a provider error or timeout the NPC's fallback line ("Marta
  Hollyhock seems lost in thought.") is shown and the message is put back in
  the input, so Enter tries again. The game never waits on the AI.

![Talking to Marta at the tavern: her reply streams in](images/village_conversation.jpg)

## NPC memory

NPCs remember the player across sessions; their memory is persisted in
[save files](#save-files), one file per NPC. Each `Npc` in the village holds
an `NpcMemory` (`scripts/npc/npc_memory.gd`). Memory has three layers:

1. **Recent**: the last interactions, kept verbatim. Every exchange of a
   conversation (the player's line and the NPC's speech) is added with the
   game time it happened at (`{"speaker", "text", "day", "time"}`). A turn
   that fell back (provider error) adds nothing: the player sends the line
   again.
2. **Rolling summary**: older history, in the NPC's own words, first person.
   When the recent layer holds more than **1,500 characters** of text
   (`rpg/memory/recent_threshold_chars`), its oldest lines are folded into
   the summary, enough to bring it down to half the threshold, by a
   **fast-tier** call that rewrites the summary from the old summary and
   those lines; they are then dropped from the recent layer. Compaction runs
   **in the background after a conversation closes**, never during one. A
   failed call changes nothing, and the next close tries again. The summary
   is at most **1,000 characters** (longer replies are cut).
3. **Core facts and attitude**: up to **8 facts** about the player, which the
   NPC adds itself with the `remember` action (at most **140 characters**
   each), and an **attitude** from -100 (hostile) to 100 (devoted), 0 for a
   stranger, with a label (hostile ≤ -60, wary ≤ -20, neutral, friendly ≥ 20,
   devoted ≥ 60). Facts are never folded into the summary. A 9th or 10th
   fact may wait; the next compaction (which then runs even without lines to
   fold) asks the model which are the least important and forgets those, or
   the oldest if its answer is unusable. Beyond 10, `remember` is refused
   until then. The attitude moves each turn by the reply's `attitude_delta`,
   rounded and **bounded to ±10 per turn**; when a reply has none, the mood
   nudges it (happy +1, annoyed -1, angry -2). The NPC's mood at the end of
   the last exchange is kept too.

**In the prompt**, under "What you know about the player": the attitude and
label, the last mood, the facts, the summary, and the newest verbatim lines
from earlier conversations (oldest first, with their game time) that fit in
**1,200 characters**, each cut at 300. Lines of the current conversation are
left out there, since they are in the user message. With all caps full the
section is about 3,850 characters (see the
[prompt budget](#npc-turn-protocol)).

**Entry format.** A line or a fact may carry an optional `source` (an NPC
id): who it was heard from, when it was not first-hand. Nothing sets it yet;
it is there so that gossip fits in without a save migration.

**Gossip**: NPCs can pass facts to each other. Each passed fact is tagged with
its source. Facts may distort as they spread; this is a feature, not a bug.

## Save files

**Decided (2026-12-12): plain JSON files under Godot's `user://` directory.**
Godot `.tres` resources were rejected as less readable and able to embed
scripts; SQLite as an extra native dependency. Saves never go into the repo
(`user://` is outside it, and `saves/` is in `.gitignore` in case).

- **Layout**: a slot is a folder, `user://saves/<slot>/` (one slot, `main`,
  for now):
  - `meta.json`: `save_version`, `created` and `saved` (UTC, ISO 8601) and
    `play_time_sec`;
  - `world.json`: one key per system: `clock` (`day`, `hour`), `player`
    (position, facing, camera), `npcs` (each NPC's position, facing, goal,
    and the place a reached goal holds it at); later inventory and quests;
  - `npc_memory/<npc id>.json`: one per NPC, its [memory](#npc-memory).

  Every file is pretty-printed (tabs, one key per line) so the owner can read
  and hand-edit it. Floats are written at full precision, so a load gives
  back exactly what was saved.
- **`SaveSystem` autoload** (`scripts/save/save_system.gd`). It does not know
  the game's systems: each one registers a section of `world.json`
  (`register_section(name, save, load)`) or a directory of the slot
  (`register_directory(name, save, load)`). The village registers the clock
  and the player, its `NpcSpawner` the NPCs and their memories. A system that
  registers after a save was loaded (the village is built after Continue)
  gets its part at once.
- **Atomic**: a save is written whole into `<slot>.tmp/`, then swapped in:
  the old slot is renamed to `<slot>.old/`, the new one renamed into place,
  and the old one deleted. A crash before the swap leaves the previous save
  as it was; a crash between the two renames is undone the next time the
  slot is used.
- **Versions**: `save_version` is 1. A save from a newer version is refused;
  an older one is brought up to date by the migrations registered in
  `SaveSystem.migrations` (none yet).
- **When**: on quit (closing the window) and on F5 (the `save_game` action),
  but only in a **game session**, started from the main menu. A scene run on
  its own, and every test, is not a session, so it never touches the
  player's save; tests that save point the save system at a test-only
  folder (`user://test_saves/`).
- **Main menu** (`scenes/ui/main_menu.tscn`, the main scene): Continue (only
  when there is a save; it loads it), New game (starts afresh; the save on
  disk is overwritten by the next save) and Quit, with a line saying when
  the save was made and how long the game has been played.

## Crafting

Crafting is **AI-judged**.

- The player describes what they try to make from the materials they have. The
  runtime AI judges whether it works and what comes out.
- Guardrails:
  - **Power budget**: the tiers and properties of the input materials bound what
    the output can be. The engine enforces the budget; the AI supplies
    plausibility and flavour.
  - **Canonization**: a successful invention is stored in a recipe registry so it
    can be reproduced. The player builds up a recipe book of their discoveries.
- Visuals: the AI must pick from a fixed set of **base item types** (e.g. blade,
  spear, gauntlet, goggles, potion, gadget, ...), each with a stock mesh and
  icon. Variation comes from the name, tint/material, stats and description.

## Player character

- A **blank slate**, created by the player.
- **Multiple races** from a high-fantasy set. A clockwork/automaton race is being
  considered as the steampunk entry point (see
  [Open questions](#open-questions)).
- Asset approach: **one shared humanoid skeleton and animation set**. Races are
  made from body proportions plus swappable heads, ears and colours.
- NPCs may react differently to the player's race. This emerges from the runtime
  prompts; it is not scripted.

## Camera and controls

- **Third-person, over the shoulder.** The camera sits on a `SpringArm3D`
  behind and slightly right of the player's head, so walls pull it in instead
  of being clipped; when it is pulled into the character, the character hides.
  Mouse look with a captured cursor, pitch clamped, scroll wheel zoom within
  limits.
- **Movement is relative to the camera.** The character turns to face where it
  walks, and plays idle, walk or run by speed. Sprint, jump and gravity; steps
  up to about 35 cm are walked up without jumping, and ramps up to 45°.
- **Default keys:** WASD or arrows to move, Shift to sprint, Space to jump, E to
  interact, Esc to release the cursor and a click to capture it again, F5 to
  save. Every
  input is an action in the project's Input Map; nothing hard-codes a key. The
  movement keys are bound by physical position, so AZERTY gets ZQSD.
- **Interaction:** anything usable (NPCs, crafting benches, doors) carries an
  `Interactable` node. The player is offered the nearest one in front of them
  within 2 m, shown as "[E] Use workbench", and the interact action uses it.
  What it did can be shown as a short message at the top of the screen
  (`Player.show_message`).
- The controller is `scenes/player/player.tscn`; `scenes/debug/player_test.tscn`
  is a test ground with a ramp, steps, a wall and a test workbench.

![Player test scene: walking, climbing steps, camera against the wall, workbench prompt](images/player_test.jpg)

## Art direction

- 3D at **modest fidelity**: "games from ~10 years ago are good enough". It must
  stay **light on the GPU** (frame cap, simple shading).
- **Flat-shaded, stylised low-poly.** This style was chosen because it lets
  mixed free asset packs blend together. Unify them with a shared palette,
  shared lighting, and optionally a toon/outline shader.
- Assets: **free packs from the internet, CC0 preferred** (e.g. Quaternius,
  KayKit, Kenney, Poly Haven). Mixing packs is expected. Licensing rules are in
  [`CLAUDE.md`](../CLAUDE.md#asset-licensing); attribution goes in
  [`CREDITS.md`](../CREDITS.md).
- **Blender**, scripted and run headless via Python, may be used to recolour
  assets, kitbash (e.g. add steampunk parts to fantasy buildings), or model
  simple props.
- **Starter set**: KayKit Adventurers (characters), KayKit Medieval Hexagon
  (buildings, fences, props, trees, rocks) and Kenney Survival Kit (workbench,
  anvil, tools, grass), under `assets/<pack>/` and listed in
  [`CREDITS.md`](../CREDITS.md). Player and NPCs share the KayKit rig: one
  skeleton with separate head, body, arm and leg meshes, which leaves room for
  races as proportions plus swappable heads. Game code names animations
  through `CharacterAnimations` (`scripts/characters/`), never by clip name.
- **Mossbrook props** (`assets/mossbrook_props/`, CC0): the steampunk accents
  (gears in three sizes, straight pipe, elbow, valve, boiler) and three
  bushes. None of the free packs had brass gears or pipes, and their bushes
  were textured leaf cards rather than flat low-poly, so these are modelled in
  code by [`tools/generate_props.gd`](../tools/generate_props.gd), which writes
  the `.glb` files. Change a model there and rerun it rather than editing the
  `.glb`. They are built at 1 unit = 1 m, so they import at scale 1.
- **Scale**: 1 unit = 1 m. Characters are used as imported (about 2.3 m to the
  top of the oversized head). Packs are brought to that scale in their
  `.import` files (`nodes/root_scale`): KayKit Medieval Hexagon ×5, Kenney ×4,
  so scenes place models at scale 1.

### Palette and lighting

The shared look lives in
[`scenes/env/world_environment.tscn`](../scenes/env/world_environment.tscn);
every outdoor scene instances it rather than setting up its own light.

- **Sky**: procedural, mid blue at the top fading to a pale blue-grey horizon.
  Ambient light comes mostly from the sky, so shadows read cool.
- **Sun**: one warm (slightly yellow) directional light, about 50° up, with
  soft shadows, shining from +X/+Z towards -X/-Z.
- **Grading**: filmic tonemapping, contrast up 5%, saturation down 5%, and
  light blue-grey distance fog. This mutes the packs' different base colours
  towards one another.
- **Palette**: wood browns, stone greys, blue roofs, and teal-leaning greens
  for foliage (both KayKit and Kenney greens lean teal; Kenney's are lighter).
  Steampunk accents are warm brass and copper with dark iron, not metallic, so
  they read as painted props next to the wood.
  If a pack clashes, recolour its palette texture rather than adding
  per-scene lighting tweaks.
- No toon or outline shader for now.

[`scenes/debug/asset_showcase.tscn`](../scenes/debug/asset_showcase.tscn) lays
out every imported model under this environment:

![Asset showcase](images/asset_showcase.jpg)

The Mossbrook props up close, and placed around Fizzwick's workshop in the
village:

![Mossbrook props](images/asset_showcase_props.jpg)

![Fizzwick's workshop](images/village_workshop.jpg)

## World

- **One hand-authored map**, authored by Claude, **grown incrementally** over the
  course of the project.

### World data

The authoring AI writes the world as **JSON under `data/`** (not Godot `.tres`
resources: JSON is easy to write, diff and review, and matches the save
format). The `WorldData` autoload (`scripts/world/world_data.gd`) loads it at
startup and validates it: required fields and their types, unique ids (an
NPC's or faction's id matches its file name), and references that resolve
(factions, relationships, schedule places, models). Each problem is reported
as one line naming the file.

- `data/lore/world.json`: the **lore bible**: `name`, `premise`, `balance`,
  `history`, `magic_and_technology`, `tone`. It goes into every NPC prompt, so
  it stays under 400 words.
- `data/factions/<id>.json`: `id`, `name`, `summary` (one line), `description`,
  `aims`.
- `data/places/<village id>.json`: a village (`id`, `name`, `description`) and
  its named `places`, each with a stable `id`, `name` and `description`. Place
  ids are what `walk_to` targets and what the map places markers for.
- `data/npcs/<id>.json`: `id`, `name`, `race` (a plain string: the race list is
  an [open question](#open-questions)), `age`, `role`, `faction` (an id, or
  `""` for none), `appearance`, `personality`, `speech_style`, `backstory`,
  `secrets`, `goals` and `knows` (lists of strings), `relationships`
  (`{"npcs": {id: attitude}, "factions": {id: attitude}}`), `schedule` (a place
  id for each of `morning`, `afternoon`, `evening`, `night`), `inventory`
  (`[{"item_id", "count"}]`), and optionally `model` (a KayKit Adventurers
  stand-in body: `Knight`, `Mage`, `Rogue` or `Barbarian`) and `quest_giver`
  with a `quest_seed` idea.

The first village is **Mossbrook**, in the realm of **Aerendel**, with four
NPCs pulling in different directions over a vote on a crystal mine at the
forest edge. [`WORLD.md`](WORLD.md) is the readable overview.

### The map

The village map is [`scenes/world/village.tscn`](../scenes/world/village.tscn),
where the game is played; the main menu (see [Save files](#save-files))
starts it. Its layout follows [`WORLD.md`](WORLD.md#the-map).

![Mossbrook from above](images/village_top_down.jpg)

- **Size**: the walkable area is about 275 × 340 m, about two minutes' walk
  (3 m/s) from the entrance in the south to the forest edge in the north.
- **Structure**: the root (`Village`, `scripts/world/village.gd`) holds the
  shared environment, the player and the map's **areas**. An area is a
  `NavigationRegion3D` holding everything it is made of: its terrain, roads,
  buildings, props, dressing, place markers and NPC spawns. There is one area,
  `Mossbrook`; more areas are added as sibling regions (or scenes instanced as
  siblings), and the place and spawn lookups search them all.
- **Ground**: a `Terrain` (`scripts/world/terrain/`) is a flat-shaded,
  vertex-coloured grid of 2 m cells with gentle noise. It conforms to the
  features authored in its area: `TerrainPad`s level and paint a patch
  (building plots, the cobbled square, the garden, fields, a pass through the
  hills), `TerrainPath`s paint roads, and a `TerrainRiver` carves its bed and
  shows its water. Each building scene under `scenes/world/props/` carries its
  own pad, so a moved building takes its level plot with it. Nodes in the
  `snap_to_ground` group (markers, spawns, props) are put on the ground when
  the terrain is built, so authoring them needs only x and z. The ground and
  its collision are built at load (with the dressing, under a second), not
  stored.
- **Dressing**: `Scatter` (`scripts/world/scatter.gd`) places grass, bushes,
  rocks and trees over an area, keeping off roads, pads and river banks, with a
  fixed seed so the layout never changes by itself. Copies are drawn with
  `MultiMeshInstance3D`s in 64 m tiles; trees, bushes and rocks get a cylinder
  collider each. Gears, pipes and a boiler stand round Fizzwick's workshop.
- **Boundaries** are natural, not invisible walls: outside the walkable area
  the ground climbs steeper than 45°, with the Elderwood on the hills to the
  north and woods all round; the river runs along the east side; a rockslide
  closes the south road's pass, and a fallen tree lies across the path into the
  Elderwood. Both are where later areas can connect.
- **Places**: one `Place` marker (`scripts/world/place.gd`) per place id in
  `data/places/`, standing where an NPC would stand (in front of a door,
  beside the well). `Village.get_place_position(id)` looks one up. Each NPC
  has an `NpcSpawn` by the place its schedule starts the day at, and the
  player starts at `PlayerSpawn`, at the village entrance, facing north.
- **Crafting bench**: the `crafting_bench` place has the Kenney workbench
  (`scenes/world/crafting_bench.tscn`), an `Interactable` that for now only
  says "The bench is not ready yet."
- **Navigation**: each area's navigation mesh is baked from its static
  colliders when the map loads, on a worker thread (about 1.5 s), so it never
  goes stale; `Village.navigation_ready` says when paths can be found. Agents
  are 0.5 m in radius and 2 m tall, climb 25 cm and slopes up to 45°.
- **Cost**: at 1920 × 1080 with V-Sync off and no frame cap, a frame takes
  1.5 to 1.9 ms (about 520 to 660 fps; under 1 ms of it on the GPU) on an RTX
  5070 Laptop GPU, against 16.7 ms at the 60 fps cap. Draw calls stay under
  500.

![The village square](images/village_square.jpg)
![The crafting bench's placeholder message](images/village_bench.jpg)
![The forest edge](images/village_forest_edge.jpg)

## First milestone

The first milestone is a vertical slice.

1. **CLI bridge proof** (before the village): a standalone proof that Godot can
   spawn `claude -p`, send an NPC prompt, and receive and validate the JSON
   response without freezing the game.
2. **One small village**:
   - walk around in third person;
   - 3–4 NPCs the player can talk to in free text;
   - one NPC can give a simple quest;
   - one crafting bench with AI-judged crafting.

## Tech choices

- **Godot 4.x**, standard (non-.NET) build. The project is on **Godot 4.8**
  (4.8-stable), installed from the official Linux binary, not the Flatpak,
  whose sandbox would block the game from spawning the host's `claude` CLI.
  CI pins the same version in `.github/workflows/ci.yml` (`GODOT_VERSION`).
- **GDScript**. Not C#, which would need the .NET build of Godot.
- **Renderer**: Forward+, with V-Sync on and the frame rate capped at 60 to stay
  light on the GPU.
- **Tests**: [GUT](https://github.com/bitwes/Gut) 9.7.1 (MIT), vendored in
  `addons/gut/`.

## Open questions

These are not decided. Do not resolve them without the owner; when one is
settled, move the decision into the relevant section above.

- **Live vs. pre-generated content**: how much world content is generated live
  during play versus pre-generated at build time. The current lean is "a lot at
  build time".
- **Combat design**: combat exists but is rare. Nothing is designed yet.
- **Race list**: the exact set of playable races (including whether there is a
  clockwork/automaton race).
