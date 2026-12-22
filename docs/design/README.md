# Design files

One file per concept: what was decided about it, when and why.
[`DESIGN.md`](../DESIGN.md) is the overview: the basic concepts, each with a
link to its file here. Decided with the owner on 2026-12-22 (#248), because
`DESIGN.md` had grown to about 5,000 lines.

## Conventions

- **One file per concept**, with a lowercase, hyphenated name:
  `world-building.md`, `npcs.md`.
- A file starts with a few lines saying **what it covers**. Its decisions
  follow, each with its **date and issue number**.
- What is **decided but not built** is marked as such.
- A decision is recorded in its concept's file **in the same change that makes
  it**.
- A file that grows past about **600 lines** is split by sub-concept.
- **A new concept** gets a new file, a line in the index below, and a paragraph
  or two in `DESIGN.md` with a link to the file.
- **`DESIGN.md` changes only** when a basic concept changes or a concept file
  is added.
- **Open questions** stay in `DESIGN.md`, as
  [one short list](../DESIGN.md#open-questions) for the whole project. Each
  entry links to the concept file that has the detail. Nothing on that list is
  decided.
- **Links** are relative, and a link to a section uses GitHub's anchor for its
  heading. [`tests/test_doc_links.gd`](../../tests/test_doc_links.gd) fails on a
  link to a file or a heading that doesn't exist, and on a script that names a
  document that doesn't exist.

## Index

The sections of `DESIGN.md` move here in #249. Until then:

- A file marked *(not yet)* doesn't exist. Whoever creates it turns its name
  into a link and removes the mark.
- The last column says where the concept's text is now. A section still in
  `DESIGN.md` is edited there; a new decision goes in the concept's file, which
  is created if it doesn't exist yet.

| File | Covers | Still elsewhere |
|---|---|---|
| `runtime-ai.md` *(not yet)* | The AI the game asks during play: providers, how a call is made, and how the engine checks every proposal (the NPC turn protocol). | [Runtime AI providers](../DESIGN.md#runtime-ai-providers), [AI proposes, engine disposes](../DESIGN.md#ai-proposes-engine-disposes) |
| `npcs.md` *(not yet)* | What NPCs are and do: their sheets, schedules, behaviour in the world, bodies and memory. | [Real-time world, slow brain](../DESIGN.md#real-time-world-slow-brain), [NPC memory](../DESIGN.md#npc-memory) |
| `conversation.md` *(not yet)* | Talking to an NPC: the free text, the window, and hiding the wait. | [Conversation](../DESIGN.md#conversation) |
| `knowledge-and-law.md` *(not yet)* | What an NPC knows, how news and rumours spread, and what the law does about a crime. | [Knowledge, events and the law](../DESIGN.md#knowledge-events-and-the-law) |
| `saves.md` *(not yet)* | The save files: what is in them, and when they are written. | [Save files](../DESIGN.md#save-files) |
| `items.md` *(not yet)* | Materials and items: base types, rarity, models, the pack and what is worn. | [Items](../DESIGN.md#items) |
| `crafting.md` *(not yet)* | AI-judged crafting at the bench, its rules and the recipe book. | [Crafting](../DESIGN.md#crafting) |
| `quests.md` *(not yet)* | Quests that come out of a conversation, and the journal. | [Quests](../DESIGN.md#quests) |
| `player-character.md` *(not yet)* | The player's body, races, the character creator, gear and hair; the camera and the controls. | [Player character](../DESIGN.md#player-character), [Camera and controls](../DESIGN.md#camera-and-controls) |
| `progression.md` *(not yet)* | How the character grows, by learning. | [`PROGRESSION.md`](../PROGRESSION.md), [Character progression](../DESIGN.md#character-progression) |
| `art-direction.md` *(not yet)* | The look of the 3D world: style, materials, palette, lighting and the AI asset pipeline's place in it. | [Art direction](../DESIGN.md#art-direction) |
| `assets.md` *(not yet)* | An asset's life from draft to approved, and the rules for rebuilding one. | [Asset lifecycle](../DESIGN.md#asset-lifecycle) |
| `trees-and-foliage.md` *(not yet)* | The procedural trees and bushes. | [Trees and foliage](../DESIGN.md#trees-and-foliage) |
| `ui.md` *(not yet)* | The interface: the design system in Godot, the components and the screens. | [UI](../DESIGN.md#ui) |
| `settings.md` *(not yet)* | The player's settings, and the graphics techniques they switch. | [Settings](../DESIGN.md#settings) |
| `world-building.md` *(not yet)* | The world: its data files, its size and layout, and the map. | [World](../DESIGN.md#world) |
| `tech.md` *(not yet)* | The engine, the tools and their versions. | [Tech choices](../DESIGN.md#tech-choices) |

These are not design files, and stay where they are: [`WORLD.md`](../WORLD.md)
(the authored world, for the owner) and
[`ASSET_PIPELINE.md`](../ASSET_PIPELINE.md) (the runbook for the AI asset
pipeline).
