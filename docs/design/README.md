# Design files

One file per concept: what was decided about it, when and why.
[`DESIGN.md`](../DESIGN.md) is the overview: the basic concepts, each with a
link to its file here. Decided with the owner on 2026-12-22 (#248), because
`DESIGN.md` had grown to about 5,000 lines; #249 moved its sections here.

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
- **`DESIGN.md` changes only** when a basic concept or an open question
  changes, or a concept file is added.
- **Open questions** stay in `DESIGN.md`, as
  [one short list](../DESIGN.md#open-questions) for the whole project. Each
  entry links to the concept file that has the detail. Nothing on that list is
  decided. Those about character progression are one entry there, and listed in
  [`progression.md`](progression.md#open-questions).
- **Links** are relative, and a link to a section uses GitHub's anchor for its
  heading. [`tests/test_doc_links.gd`](../../tests/test_doc_links.gd) fails on a
  link to a file or a heading that doesn't exist, and on a script that names a
  document that doesn't exist.

## Index

| File | Covers |
|---|---|
| [`runtime-ai.md`](runtime-ai.md) | The AI the game asks during play: providers, how a call is made, and how the engine checks every proposal (the NPC turn protocol). |
| [`npcs.md`](npcs.md) | What NPCs are and do: their sheets, schedules, behaviour in the world, bodies and memory. |
| [`conversation.md`](conversation.md) | Talking to an NPC: the free text, the window, and hiding the wait. |
| [`knowledge.md`](knowledge.md) | What an NPC knows, and how news and rumours of what happens spread. |
| [`law.md`](law.md) | A crime and what follows: witnesses, suspicion, conduct, the law, the council hearing and the ways back. |
| [`saves.md`](saves.md) | The save files: what is in them, and when they are written. |
| [`items.md`](items.md) | Materials and items: base types, rarity, models, the pack and what is worn. |
| [`crafting.md`](crafting.md) | AI-judged crafting at the bench, its rules and the recipe book. |
| [`quests.md`](quests.md) | Quests that come out of a conversation, and the journal. |
| [`player-character.md`](player-character.md) | The player's body, races, the character creator and the animations; the direction for movement; the camera and the controls; swimming, climbing and ladders. |
| [`dryads.md`](dryads.md) | The dryads: how they must look, the body of vines and leaves, what makes two of them differ, and how playing one will work. |
| [`gear.md`](gear.md) | Gear on a body: fitting a piece, its colours, and holding a weapon. |
| [`hair.md`](hair.md) | How hair and beards are made and worn: the method, the tool, the shader and the format. |
| [`hairstyles.md`](hairstyles.md) | The hairstyles and beards themselves, group by group, and what was fixed in their look. |
| [`progression.md`](progression.md) | How the character grows, by learning. |
| [`art-direction.md`](art-direction.md) | The look of the 3D world: the ambition and the hardware it must run on, style, materials, palette and lighting; the AI asset pipeline's place in it, the review of its output and its licences. |
| [`assets.md`](assets.md) | An asset's life from draft to approved, and the rules for rebuilding one. |
| [`nature.md`](nature.md) | What grows and lies on the continent, and where: trees, bushes, flowers, other plants and rocks, each with its state. |
| [`trees-and-foliage.md`](trees-and-foliage.md) | The procedural trees and bushes. |
| [`ui.md`](ui.md) | The interface: the design system in Godot, the components and the screens. |
| [`settings.md`](settings.md) | The player's settings, and the graphics techniques they switch. |
| [`world-building.md`](world-building.md) | The world: its data files, its size and layout, and the map. |
| [`peoples-and-settlements.md`](peoples-and-settlements.md) | The peoples and how they live, the sizes of their houses, and where the cities, towns, camps and groves are. |
| [`towns.md`](towns.md) | How a town is thought up, from who lives there; its land and its plots; what its houses are like, outside and inside; which towns come first. |
| [`buildings.md`](buildings.md) | What holds for everything that is built and larger than a person, a house or not: crooked, built bit by bit, kept by means; how the generator of the plots does that, and what doesn't follow it yet. |
| [`houses.md`](houses.md) | How a house is described and made: its plan and its sizes, how it shows in what steps it was built, its roof, the light in its rooms and its doors; how to walk through one. |
| [`plots.md`](plots.md) | What lies round a house: how its edge, garden and yard are described and laid out, what can stand there, and how to see and check one. |
| [`day-and-night.md`](day-and-night.md) | The sky over a day: the sun, dusk, the stars and the two moons with their phases, and the light they give. |
| [`sky-and-weather.md`](sky-and-weather.md) | The weather by region: rain, mist, wind, storms and snow; the clouds, the days with a copper or a green sun, clouds that remember a forest, low cloud in the valleys and smog; dust falls, ember rain and quiet snow; what another weather can set. |
| [`wind.md`](wind.md) | The wind: how strong it is and when, and what goes by it. |
| [`playtest-notes.md`](playtest-notes.md) | What the owner writes down while playing, with the place and a picture, and how Claude goes through it. |
| [`tech.md`](tech.md) | The engine, the tools and their versions. |

These are not design files, and stay where they are: [`WORLD.md`](../WORLD.md)
(the authored world, for the owner), with
the people of each town in [`docs/towns/`](../towns/honeywell.md), and
[`ASSET_PIPELINE.md`](../ASSET_PIPELINE.md) (the runbook for the AI asset
pipeline).
