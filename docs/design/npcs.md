# NPCs

What NPCs are and do: their sheets, schedules, behaviour in the world, bodies
and memory. What is built today is still described in `DESIGN.md`, under
[Real-time world, slow brain](../DESIGN.md#real-time-world-slow-brain),
[NPC memory](../DESIGN.md#npc-memory) and, for the fields of a sheet,
[World data](../DESIGN.md#world-data), until #249 moves it here.

Both decisions below were made with the owner on 2026-12-22 (#250), while
planning the real world: 4 to 6 cities and about 50 towns, so more than 10,000
residents.

## Idle behaviour needs no LLM

**Decided on 2026-12-22 (#250), not built.**

- **An NPC's idle activity is a weighted random pick** from an activity list of
  its own. Claude writes the list at build time, with the rest of the sheet.
- The weights may shift with the NPC's state, for example after an event in the
  [event log](../DESIGN.md#world-events), by plain rules. In most cases that is
  not needed.
- **Dropped:** consulting the LLM about an NPC's goals periodically, roughly
  once per in-game day. It was planned but never built. What the AI would pick
  is in most cases no better than a random pick, and a daily call for each of
  10,000 residents cannot work.
- **What stays:** the LLM in conversations, and the `walk_to` goal an NPC can
  take on in one. Whether the LLM is also consulted when a notable event happens
  near an NPC was not discussed, so that line in `DESIGN.md` is unchanged.
- **A consequence:** an NPC in a part of the world that isn't loaded needs no
  simulation. When its surroundings load, what it is doing can be worked out
  from who it is, the time and a seed.

Today there is no activity list: an NPC walks to the place its schedule names
for the time of day, waits 4 to 10 s, and wanders to another spot within 2 m
(`scripts/npc/npc.gd`). No LLM is called for that either.

## Every resident has a full sheet

**Decided on 2026-12-22 (#250). Only Mossbrook's four are written.**

- **Every NPC in the world gets a full authored sheet**, like Mossbrook's four
  in `data/npcs/`. It is written once, settlement by settlement, as the towns
  and cities are built. The owner's reason: it makes the world more real, and
  there is no downside to writing the sheets over time.
- **Not everyone has a secret, or a quest seed**: a minority has them. A sheet
  without a quest seed leaves `quest_seed` out. A sheet without a secret has an
  empty `secrets` list: the field stays required, so that having none is written
  down and not forgotten.

### Known costs

These are not decisions. They are problems for tools to solve when the first
town is built:

- **Consistency**: relationships, households, homes and workplaces have to agree
  across all of a settlement's sheets. The idea is a census tool that lays out
  the skeleton before the sheets are written.
- **Sameness**: the sheets must not all sound alike.
- **Review**: nobody reads 10,000 sheets, so they are reviewed by checks and
  samples.
- **Loading**: `WorldData` loads every sheet at start.
- **Tests**: some tests loop over every NPC.
- **Portraits**: at about 55 KB each, they cannot all be committed.
