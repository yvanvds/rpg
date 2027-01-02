# Design

This is the overview of what this project is building: the basic concepts, each
with a link to its own file under [`docs/design/`](design/README.md), which has
the index and the conventions. The decisions about a concept, with their dates
and issue numbers, are in its file, which is the source of truth for it. When a
decision changes, update the document that holds it in the same change that
implements it. Questions that are not yet settled are listed under
[Open questions](#open-questions) and must not be treated as decided.

## Vision

- A **personal-experiment 3D RPG** in Godot, built to goof around in during the
  evening. It is not commercial. Others may pick it up, but that is secondary.
- **The look, the movement and the liveliness of the world are meant to be good**,
  by the measure of what today's hardware and engine can do, and the game should
  be playable on a modest gaming laptop (#280; see
  [Ambition and hardware](design/art-direction.md#ambition-and-hardware)).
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

## The concepts

### Runtime AI

The game asks an LLM through a pluggable provider; the first one is the local
Claude Code CLI. A call takes seconds, so calls never block the game, are few,
and go mainly to what is near the player. The core rule is **AI proposes, engine
disposes**: the model returns structured JSON, and the engine checks every
action in it against the real rules and state before applying it.

More: [Runtime AI](design/runtime-ai.md), with the providers, the
[NPC turn protocol](design/runtime-ai.md#npc-turn-protocol) and the prompt
budget.

### NPCs

The world runs in real time and NPCs are ordinary game AI: they follow a
schedule, walk and wander. The LLM is the slow brain, asked only when it
matters, such as when the player talks to one. Every NPC gets a full
authored sheet, and remembers the player across sessions.

More: [NPCs](design/npcs.md).

### Conversation

The player talks to NPCs in free text; there are no dialogue options. The reply
streams in while the game clock is paused, and what the NPC does in it (a gift,
a quest, walking somewhere) really happens, once the engine has checked it.

More: [Conversation](design/conversation.md).

### Knowledge and events

An NPC's knowledge is local by design: a prompt carries what this NPC would
know, not the whole world. It can think back on what it knows in depth, and
tells far places only as blurred rumours. Killings, thefts and threats are
events the engine records, and the news of them spreads from NPC to NPC.

More: [Knowledge and events](design/knowledge.md).

### Crime and the law

NPCs know of a crime only through witnesses, evidence and what they are told,
so the player can get away with things. Suspicion can lead to a report, and
whoever keeps the law in a village decides what follows, up to a hearing before
the council. There is always a way back, but never by time passing.

More: [Crime and the law](design/law.md).

### World building

One hand-authored map, written by Claude as data files and grown step by step.
The first village is Mossbrook, in the realm of Aerendel; [`WORLD.md`](WORLD.md)
is the readable overview of what is in it. The game is played on a
continent of about 16 × 16 km with ocean all round it, which Claude lays out in
a spec file and the owner judges from pictures. The village will be one place on
it; until then nothing is built on the continent and no NPCs live there, and the village with
everything in it is a map of its own, started by hand.

More: [World building](design/world-building.md), with
[the continent](design/world-building.md#the-continent),
[the game on it](design/world-building.md#the-game-on-the-continent), the format of the data
and the village's map.

### Peoples and settlements

Humans, elves, dwarves and gnomes live in cities and towns, mostly mixed; goblins
in camps, and dryads and fairies in groves. The continent has a plan of six cities,
about 50 towns, and the camps and groves, each with its reason to be there. They are
places on the map; each is built later, one at a time.

More: [Peoples and settlements](design/peoples-and-settlements.md).

### Towns and houses

A town starts from who lives there: its households are made up first, and its houses,
yards and quirks follow from them. A house is generated from a description, as one room
that grew over time, and the player can enter every one. The first towns,
Honeywell and Reedby, are built, and still empty. Human towns on the Goldmead come first.

Round each house lies its plot: a garden, and a yard that shows what the household does.

Everything that is built, a house, a mill or a stand, looks as if people made it without a ruler, added to it
when they had to, and kept it up as far as they could afford.

More: [Towns and houses](design/towns.md), [Buildings](design/buildings.md) for what holds for all of them,
[Houses](design/houses.md) for how one is made, and [Plots](design/plots.md) for what lies round it.

### Dryads

The forest spirits: persons with a body of living wood, moss and leaves, on the
skeleton and the animations that everybody shares. They wear nothing and imitate
neither hair nor clothes. For now they are NPCs; one that is played, later, grows its
gear instead of making it.

More: [Dryads](design/dryads.md).

### Day and night

A day passes in 24 minutes, with dusk, dawn and a dark night with stars. Two
moons in different colours cross it, each with phases of its own that follow from
the clock's day, so the nights differ, and both are full together only seldom.
They light the land, and later magic and vows can depend on them.

More: [Day and night](design/day-and-night.md).

### Sky and weather

Clouds drift over the open world and lay their shade on it. Now and then the sky does something of its own: a copper sun when Gearhaven's boilers run hot,
a pale green one after a fall of magic dust, clouds in the shape of a forest that was cleared, and valleys full of cloud in the morning. There is rain, mist, wind, storm
and snow, each as often as suits the region, and one sees it coming. All of it follows from the save and the clock. On one day in five magic comes loose somewhere: a fall of glowing
dust that one can gather, rain with sparks in it, or a snow that swallows sound.

More: [Sky and weather](design/sky-and-weather.md).

### The wind

One wind blows over the open world. It rises and falls at random, over hours and
within minutes, mostly between a calm and a breeze and seldom to a storm, and the
grass, the leaves, the snow and the sand go by it.

More: [The wind](design/wind.md).

### Player character

A blank slate, made by the player in a deep character creator without guard
rails. The races are human, elf, dwarf, gnome and goblin. Every humanoid shares one
parametric base body, one rig and one set of animations, and NPCs use the same
system. The game is third-person, over the shoulder. Characters are meant to move
in a lively way: gaze, hands and lean on top of the clips, and small habits of
their own.

More: [Player character](design/player-character.md), with the camera, the
controls and [the direction for movement](design/player-character.md#movement-and-liveliness).

### Gear

Gear shows on the character: chest, head and weapon first. A piece follows the
shape of any body, and takes three colours of its own, like dyes.

More: [Gear](design/gear.md).

### Hair and beards

Hair and beards are built from data files, as clumps and braids swept along
guide curves, not made by the AI asset pipeline. Any race may wear any style.

More: [Hair and beards](design/hair.md) for how they are made and worn, and
[Hairstyles and beards](design/hairstyles.md) for the styles.

### Character progression

**Not built yet.** The character grows by **learning**: there are no levels and
no generic experience points, and a patient character can master everything.
Each field is learned in its own way. Crafters get better by crafting, mages by
reading and by talking to other mages, and fighters by boasting to a warrior
about a move they never did. Learning a spell or a move uses up something the
player gathered for it: insights for magic, deeds for fighting. What is
decided, what is only a direction and what is still open is in
[`progression.md`](design/progression.md).

### Items

Every item is a material or is made on one of a fixed list of base types, each
with a stock model and icon, so the AI can never invent an item the game cannot
draw. Materials have tiers and properties, which decide what can be made of
them.

More: [Items](design/items.md).

### Crafting

Crafting is judged by the AI: the player chooses materials and describes what
they try to make. The materials set a power budget, which the engine holds the
result to. What works is kept in the recipe book, and can be made again without
the AI.

More: [Crafting](design/crafting.md).

### Quests

Quests come out of a conversation: an NPC proposes one, and the engine checks it
and owns its state from then on. There are no hand-scripted quests.

More: [Quests](design/quests.md).

### Save files

Saves are plain JSON files in Godot's `user://` directory, readable by hand and
never in the repo. The game saves on quit and on F5.

More: [Save files](design/saves.md).

### Art direction

Painterly stylised realism: materials that are recognisable first and then
stylised, stylised proportions, a strong palette and atmosphere. The bar for
fidelity is what today's hardware and engine can do; the graphics presets keep the
game playable on a modest gaming laptop. The landscape starts from good free scans
and models. Other assets are made by scripts or by an AI asset pipeline on a rented
GPU. They replace the starter set's one at a time.

More: [Art direction](design/art-direction.md), with the review of the
pipeline's output and its licences. The runbook is
[`ASSET_PIPELINE.md`](ASSET_PIPELINE.md).

### Nature

Each forest and region of the continent has its own trees, flowers and rocks, real
and invented. The trees have autumn colours with some less natural ones among them,
but that is only a palette, not a theme. What is special stands out by glow, shape
and size, not by colour.

More: [The nature of the continent](design/nature.md).

### Trees and foliage

Trees and bushes are procedural: a trunk and branches built from a data file
per species, with cards of leaves along the last branches.

More: [Trees and foliage](design/trees-and-foliage.md).

### Asset lifecycle

A generated asset is a draft until it is approved, and an approved asset is
never recreated, unless an issue gives a reason to. The manifest lists every one
of them, with the tool that made it.

More: [Asset lifecycle](design/assets.md).

### UI

The interface follows the Brass & Vellum design system: cast brass, dark iron,
wood and vellum. Its tokens are mapped into a Godot theme by a tool, and screens
are built from shared components.

More: [UI](design/ui.md).

### Settings

One window for the player's settings, for now the graphics and the interface. A
graphics setting only turns a technique on or off and picks its quality; how it
looks belongs to the art direction.

More: [Settings](design/settings.md).

### Playtest notes

The owner judges the world by playing in it. A key writes down what is wrong
there, with a picture and the command that leads back to that place, and
Claude goes through the notes afterwards. A released game has no such key.

More: [Playtest notes](design/playtest-notes.md).

### Tech choices

Godot 4 (the standard build) and GDScript. Blender and the AI asset pipeline are
build-time tools that the game never needs.

More: [Tech choices](design/tech.md), with the versions and the tests.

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

**Status (2026-12-12, after #16): playable.** Every item above is done:

- [x] CLI bridge proof: `scenes/debug/npc_chat_debug.tscn` (#5, #6).
- [x] Walk around Mossbrook in third person (`scenes/world/village.tscn`; since
  #378 a map [started by hand](design/world-building.md#the-map)).
- [x] Four NPCs to talk to in free text, who remember the player across
  saves ([Conversation](design/conversation.md), [NPC memory](design/npcs.md#npc-memory)).
- [x] Marta, the quest giver, offers a quest of her own making, which can be
  accepted, done, saved part way and turned in for a reward
  ([Quests](design/quests.md)).
- [x] The crafting bench with AI-judged crafting and a recipe book
  ([Crafting](design/crafting.md)).

## Open questions

These are not decided. Do not resolve them without the owner; when one is
settled, move the decision into its concept's file
([`docs/design/`](design/README.md)).

- **Asset triage**: the [queue and triage](design/art-direction.md#queue-and-triage) workflow is a
  work in progress. Still open: how often a `cleanup:<defect>` tag must
  recur before it becomes a pipeline issue, and after how many sessions the
  owner stops auditing Claude's culling.

- **Live vs. pre-generated content**: how much world content is generated live
  during play versus pre-generated at build time. The current lean is "a lot at
  build time". (See [World building](design/world-building.md).)
- **Combat design**: combat exists but is rare. The owner said on 2026-12-28 that
  fighting will come, but that the game isn't centred on it: no monsters
  everywhere, but perhaps aggressive animals, and hunting. Nothing more is designed yet. How
  the player gains moves is recorded in
  [`progression.md`](design/progression.md#fighting); they need a fixed list of
  effects the engine can execute
  ([what it depends on](design/progression.md#what-it-depends-on)). The combat design
  itself stays open.
- **Character progression**: which fields of learning get in, whether respect is
  one value, and more, listed in
  [its own file](design/progression.md#open-questions).
- **Race list**: human, elf, dwarf, gnome and goblin are playable (see
  [Player character](design/player-character.md)). It is decided that dryads
  follow, and that fairies are NPCs only for now
  ([The peoples](design/peoples-and-settlements.md#the-peoples)). Still open: the
  clockwork/automaton race.
- **Gear and NPCs**: can an NPC `give_item` gear it is wearing, and is a gear
  item given to an NPC worn? (See [Gear](design/gear.md).)
- **NPC weapons on display**: is an NPC's weapon always shown, or can it be
  stowed or sheathed (on the back or belt, or not shown) and drawn when
  needed? There is no stowed state yet: for now a worn weapon is always shown
  in the hand (see [NPCs in the village](design/npcs.md#npcs-in-the-village)).
- **Towns and houses**: the houses of the other peoples, locks, furniture, and what
  follows after the first three towns, listed in
  [their own file](design/towns.md#still-open).
- **Guards**: armed NPCs whose job is to carry weapons, and what that means
  for their schedules and behaviour; and what needs combat: `arrest`,
  resisting it, and a watch that comes after the player. (What the law does
  without fighting is built: see [The law](design/law.md#the-law).)
- **Villagers under attack**: how villagers react, there and then, if the
  player attacks them. There is no combat against NPCs yet; this belongs
  with **Combat design** above. What they learn of it and how the village
  responds afterwards is decided (see [World events](design/knowledge.md#world-events)), and
  so is that kin may take revenge where the law does nothing, once combat
  exists.
