# NPCs

What NPCs are and do: their sheets, schedules, behaviour in the world, bodies
and memory. The fields of a sheet are in
[World data](world-building.md#world-data).

Two decisions here, [Idle behaviour needs no LLM](#idle-behaviour-needs-no-llm)
and [Every resident has a full sheet](#every-resident-has-a-full-sheet), were
made with the owner on 2026-12-22 (#250), while planning the real world: 4 to 6
cities and about 50 towns, so more than 10,000 residents.

## Real-time world, slow brain

- The world runs in **real time**. An NPC's moment-to-moment behaviour is
  ordinary game AI: navmesh movement, schedules, simple behaviours.
- The LLM sets **goals**. It is consulted only at meaningful moments:
  - when the player talks to the NPC;
  - when a notable event happens near the NPC.

  What an NPC does when idle needs no LLM: see
  [below](#idle-behaviour-needs-no-llm).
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
- **Sun and moons**: `SunCycle` turns the sun with the clock, from 06:00 to
  20:00, and lights the night by two moons ([Day and night](day-and-night.md)).
- **Bodies** (#41): the village's `NpcSpawner` puts one `Npc`
  (`scenes/npc/npc.tscn`, a `CharacterBody3D`) at each NPC's spawn, and
  `NpcBody` builds its model, so each NPC looks different:
  - An NPC whose sheet has a `body` is on the player's
    [base-body system](player-character.md): a fresh base body puts on the
    [gear](gear.md) of the body's `equipment` (`Npc.equipment`, an
    `Equipment` filled by `Equipment.from_entries`, in each item's colours),
    is shaped to the body's `CharacterAppearance` and is baked with its gear,
    like the player's. Its walk plays at the speed that keeps the feet on
    the ground for its legs, as the player's does, and its nameplate floats
    0.35 m over its head, its head piece or its hair, whatever its height
    (a held weapon and hidden hair do not count). Marta (human), Elowen
    (elf), Brannoc (dwarf) and Fizzwick (gnome, #384) are.
  - An NPC without one (or whose `body` cannot be read) gets the KayKit
    model its sheet's `model` names (Knight by default), with the model's
    weapons and shields hidden. Nobody in the village is.
  - A [dryad](dryads.md) has a body of vines and leaves on the same skeleton, and wears nothing (#385).
  - Every other NPC wears [underwear](gear.md#underwear) (#299): the plain set, or what
    its sheet's `body.equipment` names in `under_top` and `under_bottom`. The
    top is there only when the body has a bust, because the clothes follow the
    body and never a gender (#373): Marta and Elowen wear one, Brannoc does
    not. A sheet may name a top for anybody, or say that there is none
    (`null`), but the data check refuses that for an NPC with a bust or one
    that is not an adult, and it refuses an empty `under_bottom`.
  - A sheet's `body.equipment` may fill the `weapon` slot like any other
    slot (#69); most villagers leave it empty for now. A worn weapon is held
    in the right hand and carried as the player carries one when not
    fighting: the hand closed round the handle, pointing down along the leg,
    in the item's colours (see [Gear](gear.md)). A staff is carried upright
    instead, like a walking staff (#70). There is no stowed state: a worn
    weapon is always shown in the hand. Brannoc carries his smith's hammer,
    and Elowen her leaf-carved staff.
  - Worn gear is not in the NPC's `inventory`, so `give_item` cannot give
    it (whether it should is an [open question](../DESIGN.md#open-questions)).
  - The NPC bodies are outside the map's areas, so they are not baked into
    the navigation mesh.
- **Schedules**: an NPC walks (2 m/s on the base body, scaled by its legs:
  see [Movement speed per body](player-character.md)) along a navigation path
  to the place its schedule names for the time of day, then stands about
  there: it waits 4–10 s, then wanders (1 m/s, scaled the same) to another
  spot within 2 m of the marker.
  Nothing moves until the navigation mesh is baked. NPCs avoid each other
  with their `NavigationAgent3D`'s avoidance, and the player through a
  `NavigationObstacle3D` on the player; an NPC that makes no headway for a
  few seconds gives up where it is.
- **Goals**: `Npc.set_goal({"type": "walk_to", "place": "<place id>"})`
  overrides the schedule until the NPC gets there; it then stays at that
  place until the time of day changes, when the schedule leads again. An
  unknown place is refused with a reason. This is what the `walk_to` action
  applies.
- **Talking**: each NPC has an `Interactable` with the prompt "Talk" and
  its name. Using it opens the [conversation](conversation.md): the NPC stops
  and faces the player, [looking them in the face](#looking-at-people), until the conversation ends (or the player ends up
  more than 4 m away), then goes back to its schedule.
- **Near the player**: a nameplate (`NpcNameplate`) shows over an NPC's
  head within 10 m of the player: the name in Cinzel (`title-md`, in
  `accent-text`) and the sheet's role under it in the flavour style, both
  with a dark outline to read over the world. In the close view of a
  [talk](conversation.md#the-camera) there are none. `Npc.distance_to_player()` and
  `NpcSpawner.npcs_near_player(radius)` are cheap, for picking the NPCs that
  get LLM time.

![Talking to Marta at the well, the tavern in the evening and the smithy at night](../images/village_npcs.jpg)
![Brannoc, Marta and Elowen on their base bodies next to Fizzwick on KayKit, a conversation with each, and Elowen standing and walking with her staff (tests/test_npc_bodies_village.gd)](../images/npc_bodies.jpg)

## Idle behaviour needs no LLM

**Decided on 2026-12-22 (#250), not built.**

- **An NPC's idle activity is a weighted random pick** from an activity list of
  its own. Claude writes the list at build time, with the rest of the sheet.
- The weights may shift with the NPC's state, for example after an event in the
  [event log](knowledge.md#world-events), by plain rules. In most cases that is
  not needed.
- **Dropped:** consulting the LLM about an NPC's goals periodically, roughly
  once per in-game day. It was planned but never built. What the AI would pick
  is in most cases no better than a random pick, and a daily call for each of
  10,000 residents cannot work.
- **What stays:** the LLM in conversations, and the `walk_to` goal an NPC can
  take on in one. Whether the LLM is also consulted when a notable event happens
  near an NPC was not discussed, so that line [above](#real-time-world-slow-brain) is
  unchanged.
- **A consequence:** an NPC in a part of the world that isn't loaded needs no
  simulation. When its surroundings load, what it is doing can be worked out
  from who it is, the time and a seed.

Today there is no activity list: an NPC walks to the place its schedule names
for the time of day, waits 4 to 10 s, and wanders to another spot within 2 m
(`scripts/npc/npc.gd`). No LLM is called for that either.

How an NPC should move while it does all this, with small habits on top of its routine, is in
[Movement and liveliness](player-character.md#movement-and-liveliness) (#280). Its gaze is built:

### Looking at people

NPCs look at the player who comes by, and at each other (#281). It is plain game AI, with no
LLM call: [`NpcAttention`](../../scripts/npc/npc_attention.gd) picks whom to look at, and
[the gaze](player-character.md#the-gaze) turns the head while the NPC walks or stands on. All the
numbers are first guesses, at the top of that script.

- **The player in view is looked at for a moment**, 1 to 5 s, and then left alone for 10 to 28 s.
  Within 3.5 m a newcomer is always looked at. Between that and 6 m, and on a second pass, it is a
  matter of chance.
- **In view** means within 80° of straight ahead, with nothing but people between the two faces.
- **No two NPCs are the same**: how curious one is, how long it looks and how quickly it turns
  come from a seed made of its id.
- **What it knows of the player shows.** One that thinks well of them looks up to twice as long.
  One that is wary (it suspects them enough to refuse trade, was last afraid of them, holds a
  grievance, or has an attitude of -20 or less) watches them from 9 m, for 5 to 12 s at a time,
  with a break of a few seconds.
- **NPCs within 4 m of each other** exchange a look every 5 to 16 s, and the other looks back
  more often than not.
- **In a talk** the NPC looks at the player's face, and after them for a moment when it ends.
- **A KayKit stand-in** (Fizzwick) has no gaze, but others look at him.
- An NPC only looks round, five times a second, while the player is within 25 m.

`tools/render_gaze_look_test.gd` renders it as films, for judging it by eye.

### Speaking

An NPC gestures when it speaks, not all through a talk (#310). `Npc.speak()` and
`Npc.stop_speaking()` mark when its speech comes in, and `Npc.is_speaking()` says whether it does.

- **The gesture lasts as long as the speech**, but at least once through its clip (2.9 s), so that
  a short answer has a whole one. It rises out of the idle and sinks back into it in half a
  second each.
- **Only the upper body gestures** (#312, [`Gesture`](../../scripts/characters/gesture.gd)): the
  arms and hands take the talk clip's pose, and the hips and legs go on with the idle, so that the
  feet stay where they are. The back keeps the idle's upright posture and only moves along a
  little, as the talk clip stands bent forward with the hips turned; the arms are turned down
  by as much as it bends, so that the hands stay at the waist. The
  [gaze](#looking-at-people) turns the head over both.
- **An NPC that holds something gestures with its free hand** (#319): Elowen with her staff and
  Brannoc with his hammer. The holding arm stays as the idle has it. The free one turns
  outwards, as the clip's hands meet before the belly, where the staff is. An NPC with empty
  hands (Marta) uses both.
- **A KayKit stand-in** (Fizzwick) has no such split: he plays his whole cheer clip, once.
- **While the player types or the NPC thinks** it stands in its idle and looks at the player.
- **When the talk ends**, the gesture ends too, also halfway.
- **0.6 s without new speech** counts as silence: a reply's actions come in after its words.

To judge it by eye: the scenes `gesture`, `gesture_beard` and `gesture_elf` of
`tools/render_gaze_look_test.gd`.

### Moods and speech

The face of an NPC on the base body shows what it feels and that it speaks (#286;
[Faces that live](player-character.md#faces-that-live)).

- **In a talk** it shows the mood of the turn (`Npc.show_mood()`), from the moment the reply starts
  to stream in: the mood is the first thing in the [reply](runtime-ai.md#npc-turn-protocol). It
  holds it, more lightly, until the next turn's.
- **The mouth moves while speech comes in** (`Npc.is_speaking()`) and stops with it. A reply that
  comes in at once shows no moving mouth, and the gesture, which is played out, goes on after it.
- **At rest** the face lightly shows what the NPC makes of the player: happy when it is fond of
  them (an attitude of 18 or more), and annoyed, or afraid if it last was, when it is
  [wary](#looking-at-people). Otherwise it shows the sheet's `resting_mood`: Marta's is happy,
  Brannoc's annoyed and Elowen's sad. A neutral mood in a talk is this face too, and so is an
  unknown one.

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
  the skeleton before the sheets are written. A town's file is that skeleton
  ([How a town is written down](towns.md#how-a-town-is-written-down), #491).
- **Sameness**: the sheets must not all sound alike.
- **Review**: nobody reads 10,000 sheets, so they are reviewed by checks and
  samples.
- **Loading**: `WorldData` loads every sheet at start.
- **Tests**: some tests loop over every NPC.
- **Portraits**: at about 55 KB each, they cannot all be committed.

## The burning bush

**Built in #462 (2026-12-30).** The [burning bush](nature.md#trees-that-mages-made) in the desert talks. The
owner chose its character and what is behind it; the story is in
[`WORLD.md`](../WORLD.md#the-burning-bush), and its sheet in
[`data/voices/burning_bush.json`](../../data/voices/burning_bush.json).

- **A talk with it is a talk with an NPC**: the same window, prompt, checks and memory.
  `TalkingBush` ([`scripts/npc/talking_bush.gd`](../../scripts/npc/talking_bush.gd)) is an `Npc` without a body,
  a gaze or a schedule: the bush that one sees and bumps into is the world's, and this
  is only its voice. The humour comes from its pride: it never jokes.
- **It is a voice, not a resident.** Its sheet has no schedule, goods, relationships or faction, and it has no part in the news,
  the law or the quests. `WorldData.get_npc` finds it, `npc_ids()` doesn't list it.
- **It can't go anywhere or bring anything**, by the engine: `RootedWorldHooks` names the actions that it can never do
  (`impossible_actions`), so that its prompt doesn't offer them, and refuses one that the model proposes all the same.
- **What it says by itself is written**, and the engine picks it: no LLM is asked. The lines are in the sheet's `calls`, and all of a list are
  used before one comes again.

  | List | When |
  |---|---|
  | `first` | the player comes within 9 m for the first time |
  | `near`, `known`, `fond`, `wary` | they come again after being 30 m off, by what it remembers and its attitude |
  | `leaving`, `cut` | they walk 2.5 m from where a talk ended; `cut` when its answer wasn't there yet |
  | `gone` | they are 14 m off after a talk. Then it sulks, for up to 4 minutes |
  | `back` | they come back after that, or turn round at once |

  They show as a caption of the [HUD](ui.md), also when the bush is behind the camera. A talk opens with what it has just called, and
  the model knows that it did. That somebody walked off, and what it called after them, goes into its memory.
- **Its flames answer** (`FireLight.burns`): up when it is proud or angry, low when it is sad or sulks, flickering while it listens and beating while it
  speaks. The small light that one sees from afar doesn't follow: nobody would notice.
- **One talks to it from the edge of its fire**, 2.7 m from its middle, and the camera shows its flames where it would show a head.

`tests/test_talking_bush.gd` has what it does by itself, `tests/test_talking_bush_continent.gd` meets it in the game, and
`tests/test_talking_bush_live.gd` has four short talks with the real model.

## NPC memory

NPCs remember the player across sessions; their memory is persisted in
[save files](saves.md), one file per NPC. Each `Npc` in the village holds
an `NpcMemory` (`scripts/npc/npc_memory.gd`). Memory has three layers:

1. **Recent**: the last interactions, kept verbatim. Every exchange of a
   conversation (the player's line and the NPC's speech) is added with the
   game time it happened at (`{"speaker", "text", "day", "time"}`); a turn
   with a [lookup](knowledge.md#lookups) adds the stall and the answer as two lines of the
   NPC's, in order. A turn
   that fell back (provider error) adds nothing: the player sends the line
   again.
2. **Rolling summary**: older history, in the NPC's own words, first person.
   When the recent layer holds more than **1,500 characters** of text
   (`rpg/memory/recent_threshold_chars`), its oldest lines are folded into
   the summary, enough to bring it down to half the threshold, by a
   **fast-tier** call that rewrites the summary from the old summary and
   those lines; they are then dropped from the recent layer. Compaction runs
   **in the background after a conversation closes**, never during one. A
   failed call (an error, an empty or JSON-wrapped summary) changes nothing,
   and the next close tries again. The summary is at most **1,000
   characters** (longer replies are cut).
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
   the last exchange is kept too. The engine adds facts of its own, through
   the same checks: a quest turned in, and, when a conversation with
   [extortion](law.md#conduct) is over, whether the NPC gave in (and what it handed
   over) or stood firm.

It also keeps the NPC's **grievances** (#123; `NpcGrievances`,
`scripts/npc/npc_grievances.gd`): what the player did to it or to someone it cares
about, each `{"about": event id, "what", "base", "deeds", "day", "time"}`. The
lowest of their ceilings is the best the NPC can feel about the player:
`attitude_delta` and the mood move the attitude only below it, and a new grievance
takes a higher attitude down to it at once. Neither words, time nor compaction
touch them; see [Ways back](law.md#ways-back) for where the ceilings lie and what raises
them. A grievance that is made up for is kept, so that it does not come back. The
**gifts** that counted are remembered too (`{"id", "day"}`). A save from before
#123 has neither, and needs no migration: the NPC takes up what it knows of from
the [event log](knowledge.md#world-events).

Beside these, the memory keeps the NPC's **tellings**: what it knows only by
hearsay, in the words it tells it in (`{"id", "telling", "day", "time"}`; see
[Rumours](knowledge.md#rumours)). They are not about the player, so compaction leaves them
alone. At most **24** are kept, of at most **280 characters** each; one more
makes the NPC forget the one that has not come up for longest. A save from
before #116 has none, and needs no migration.

**In the prompt**, under "What you know about the player": the attitude and
label, the last mood, the worst grievance ("You hold the theft from Ada against
them. No words mend that, only deeds.", which takes its room from the lines), the
facts, the summary, and the newest verbatim lines
from earlier conversations (oldest first, with their game time) that fit in
**1,200 characters**, each cut at 300. Lines of the current conversation are
left out there, since they are in the user message. The tellings are not in
this section but in one of their own, and only when they come up. With all
caps full the
section is about 3,850 characters (see the
[prompt budget](runtime-ai.md#npc-turn-protocol)).

**Entry format.** A line or a fact may carry an optional `source` (an NPC
id): who it was heard from, when it was not first-hand. Nothing sets it yet;
it is there so that gossip about the player fits in without a save migration.

**Gossip**: NPCs pass on news of what happens in the world, each with its
`source`. It is blurred on the way; this is a feature, not a bug. Who knows
what is not in the NPC's memory but in the [event log](knowledge.md#world-events); the
memory holds only how the NPC tells it (a telling, under `event:<event id>`).
