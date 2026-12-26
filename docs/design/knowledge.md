# Knowledge and events

What an NPC knows, and how it learns what happens: knowledge scopes, lookups,
rumours, and the log of world events with its spread. What the village does
about a crime is in [Crime and the law](law.md); the two were one section,
"Knowledge, events and the law".

**Decided (2026-12-15, #113).** Built so far: the
[knowledge scopes](#knowledge-scopes) (#114), [lookups](#lookups) (#115),
[rumours](#rumours) of far places (#116), the log of
[world events](#world-events) with its spread (#117),
[conduct](law.md#conduct) in conversation (#118),
[witnesses and evidence](law.md#witnesses-and-evidence) with theft (#119),
[suspicion](law.md#suspicion) (#120), [the law](law.md#the-law) (#121),
[the council hearing](law.md#the-council-hearing) (#122), and
[the ways back](law.md#ways-back) (#123). That is all of it; the issues are listed under
[Order of work](#order-of-work) below.

The world is meant to grow far beyond Mossbrook. Before #114 every NPC prompt
carried the whole lore bible and the NPC's whole village, and each feature
raised the budget (8,000 → 12,000 → 14,000 characters; crafting 9,000 →
12,000). That does not scale to a big world. So prompts carry **what is
relevant, not everything**, and an NPC's knowledge is **local by design**.
This section also decides what NPCs learn of what happens in the world, and
what the law does about it.

## Knowledge scopes

- A prompt's size follows **what the NPC knows**, not the size of the world.
  Adding a region elsewhere leaves a Mossbrook NPC's prompt unchanged.
- **Lore entries** (places, regions, trades, institutions…) carry the
  **scopes** they belong to. An NPC sheet lists its scopes, each at a
  **depth**:
  - **place**: a village or a region (the smith knows Mossbrook deeply,
    the valley as common knowledge, far places by rumour);
  - **trade**: smithing, herbalism, tinkering… (a smith knows smithing
    deeply wherever they live);
  - **rank**: a mayor or council member knows regional politics and the
    other villages' leaders;
  - **route**: a travelling NPC knows the stops on their route; travellers
    carry news between places.
- Depths: **deep** (not in the prompt; reached by a lookup), **common** (in
  the prompt) and **rumour** (only a blurred rumour, below).
- The **engine selects** per turn, with no extra request: the NPC's
  `common` entries, plus the entries in its scopes whose name or alias
  comes up in the player's message or the recent lines. The lore bible
  shrinks to what everyone in the realm knows.

**As built** (#114; `NpcKnowledge`, `scripts/npc/npc_knowledge.gd`; the data
is described in [World data](world-building.md#world-data)):

- An entry's depth for an NPC comes from the scopes they share. When several
  do, **common wins**, then deep, then rumour: what is everyday knowledge in
  one scope needs no lookup because another holds it deeply. An entry that
  shares no scope with the NPC is never in its prompt.
- **What every grown-up knows of the realm** is in the scope `aerendel`, which all
  have at `common` (#389): which cities there are and whose, and how the peoples
  live. What a far city is like is an entry of its own, a rumour to most.
- A `common` entry is always in the prompt **in brief** (its one-line
  `summary`; an entry without one is given whole), and **in full** in a turn
  where its name or an alias comes up, as whole words in any case, in the
  player's message or the conversation's recent lines (the NPC's own too).
  The longest name wins: "the forest edge" does not also bring up the
  Elderwood, which goes by "the forest".
  Full texts are capped at 500 characters a turn
  (`NpcKnowledge.MENTIONED_MAX_CHARS`), newest mention first; what does not
  fit stays in brief.
- The NPC's own village is always described, and its places are listed by name
  for `walk_to`; a place's description comes in when the place is named.
- The text of a `deep` or `rumour` entry stays out of the prompt, even when
  named. A deep one is reached by a [lookup](#lookups); of a rumour the prompt
  has the NPC's own [telling](#rumours), when its name comes up. The prompt
  says which scopes the NPC knows in depth and names their topics ("You know
  smithing in depth. Topics to look up: iron and steel, tempering."), those
  that came up in the talk first, up to 120 characters of names a scope
  (`NpcKnowledge.DEEP_TOPICS_MAX_CHARS`).

## Lookups

- An NPC may propose a **`lookup`** of a topic. The engine answers only
  from the NPC's own scopes, and at most **one lookup per turn**. The model
  never gets the whole world to query: that would cost a full round trip
  each time (about 3–4 s) and undo local knowledge.
- A lookup turn takes two requests. The first reply's speech is the NPC's
  own **stalling line**, written by the model in the NPC's voice for this
  question ("Hm, tempering a blade that thin… let me think"), not a canned
  generic, as real people do. It streams at once; the answer follows in the
  second request.

**As built** (#115; `NpcBrain.take_turn`, `NpcKnowledge.find_topic`):

- The topic is an entry's id, or any text that names an entry (its name or an
  alias), so "tempering a thin blade" finds tempering, and so does a topic the
  prompt had no room to list. Deep entries come before common ones. Anything
  else is rejected with a reason ("Marta Hollyhock knows "Gearhaven" only by
  hearsay"); there is then no second request, and the first reply stands as
  the NPC's whole answer.
- The second request is the same prompt with the entry's full text in a section
  of its own, "What you have just thought back on", and without the `lookup`
  action; its user message adds the stalling line and asks for the answer that
  follows on from it. The entry goes in the **system** prompt because the user
  message holds the player's words, and facts must not come from there. Its
  text counts towards the 500 characters of lore in full.
- The actions of both replies apply, each once: one repeated in the answer is
  dropped, as is a second `lookup`, and an `end_conversation` next to a lookup,
  since an answer is still to come. The mood and `attitude_delta` are the
  answer's, so a lookup turn moves the attitude no further than any other.
- In the conversation and the memory, the stall and the answer are **two lines
  in order**, not one: the player may have heard only the first.
- If the second request fails, the turn falls back like any other, after the
  stall, and nothing is added to the memory.
- **Measured** on the smart tier (Sonnet, Brannoc on tempering, four turns):
  the first words of the stall show after 1.3–1.5 s and the first request is
  done after 2.4–2.7 s; the answer starts to show after 3.7–5.1 s and is done
  after 5.4–7.2 s. A turn without a lookup took 2.8–3.5 s.

## Rumours

- An NPC's rumour of an entry is **blurred at run time from the full
  entry**: a fast-tier request rewrites it, vaguer and possibly a little
  wrong, coloured by who is telling it. It is made the first time it is
  needed, then **kept in that NPC's memory**, so they tell it the same way
  every time. Second-hand news of [events](#world-events) is blurred the
  same way.

**As built** (#116; `NpcHearsay`, `scripts/npc/npc_hearsay.gd`):

- A rumour is needed when its name or an alias comes up, in the player's
  message or the recent lines, as for a common entry in full; its telling
  counts towards the same 500 characters. Until then the prompt says nothing
  of it.
- The NPC's first telling is made **before the turn's reply is asked for**: the
  player sees the thinking dots for longer, that once. A stalling line as in a
  [lookup](#lookups) was not chosen: the engine sees by itself that the name
  came up, where a lookup needs the model to propose it, so stalling would add a
  second smart-tier request to the turn.
- The fast tier gets the full entry and the NPC's race, role and personality
  (not its secrets), and writes one to three sentences: one or two striking
  things in other words, one of them a little wrong, coloured by who tells it.
  The smart tier never sees the full entry, only the telling, in a section
  "What you know only by hearsay" that says to tell it as such and add nothing.
- **The engine checks the telling** (#185; `NpcHearsay.is_too_exact`): one that
  copies more than four words in a row of the entry, or has 22% or more of its
  meaningful words, is thrown away and asked for once more, within the same
  20 s. A text short enough to be a telling itself (news of an event) is not
  checked: it has no particulars to lose.
- The telling is kept in the [memory](npcs.md#npc-memory), under an id. A blur that
  fails (an error, 20 s without an answer, an empty or JSON-wrapped telling,
  two that were too exact) keeps nothing: the entry is left out of that turn,
  and the next turn it comes up in tries again. Without a memory (the debug
  chat) rumours stay out.
- `NpcHearsay.telling_of(id, subject, text, …)` blurs **any** text for an NPC
  and keeps it under the caller's id (lore uses `lore:<entry id>`), for news of
  events (#117).
- **Measured** (Haiku, eight tellings of Gearhaven): 5.5–9.2 s each; the four
  made with the model's thinking off were no faster. Marta's first words came after
  10.9 s in a turn that needed a telling and after 2.8 s in the next. Her
  telling: "A gnome city far down the river, with a waterfall turning every
  wheel, and grime settling on the poor streets while moneyed folk buy up the
  engines."
- **Vague wherever the game runs** (#185). Haiku decides for itself whether to
  think first, and a telling it answers with at once (2.5 s) recites the entry.
  How often it did that depended on the working directory, which the CLI names
  in the prompt and which was then under `user://` (see
  [Runtime AI providers](runtime-ai.md#runtime-ai-providers)): 0 of 20
  times in the default one, 19 of 20 in a gate 2 shard's. So the request for a
  long text now ends with what to do instead of with the entry. News still ends
  with the news: in the shard's directory, the same closing words made 15 of 20
  tellings of a killing too vague to say that he is dead, against 0 of 20
  without them. Tellings of Gearhaven that the rules of
  `tests/test_npc_rumour_live.gd` reject, 20 requests per directory, before the
  engine's check:

  | `user://` under | before | now |
  |---|---|---|
  | `~/.local/share` (the default) | 0 | 1 |
  | a lane's `XDG_DATA_HOME` | 7 | 0 |
  | a gate 2 shard's | 15 | 0 |

  The check rejects that last one too, all 27 such tellings that were
  recorded, and none of the 128 good ones that the model thought about.

## Crafting in several steps

- Crafting may take **more than one request**: unlike a conversation, extra
  time there does not matter, as long as the panel shows that work is under
  way (it does: "The bench whirs and clanks…" with the thinking dots). When
  the base types outgrow the [crafting budget](crafting.md), a first step
  narrows them to a family before the judgement.

## World events

- **Events are engine facts**: killing, theft, conduct (insult, threat,
  extortion)… each with an actor, a target, a place, a time and a weight.
  The model never writes them; it only reacts to them, in each NPC's voice.
  **That it happened** and **who did it** are separate facts.
- **Witnesses**, at the moment of the event, kept crude on purpose (no
  vision cones, no stealth system):
  - **seen clearly** (close, in line of sight, enough light from the
    `SunCycle`): the NPC knows who did it;
  - **seen from afar or in the dark**: the NPC knows a **description**
    (`NpcPromptBuilder.player_text`: race, build, what they wear), not the
    identity, so changing clothes helps;
  - **heard** (within earshot, through walls): the NPC knows something
    happened, not who.
- **Evidence**: a body or an empty rack is **discovered** by the next NPC
  who comes by; **items carry their owner**, so a stolen item seen on the
  player or offered for sale is evidence; brief **"seen nearby"** sightings
  count once a crime there is discovered.
- **Spread** is an engine step over game time along the relationships in
  the world data: kin and close friends first, then the village, then
  neighbouring places as rumour. Each hop records its `source` (see
  [NPC memory](npcs.md#npc-memory)). There are no model conversations between
  NPCs.
- **In the prompt**, "What has been happening": the top few events by
  weight, recency and how much this NPC cares, bounded like the memory
  layers. A death stays near the top for weeks; an insult fades in days.
- **The player can get away with things**: an NPC knows of a crime only
  through witnesses, evidence or what it was told.

**As built** (#117; `WorldEvents`, `scripts/world/world_events.gd`, and
`NpcNews`, `scripts/npc/npc_news.gd`). [Conduct](law.md#conduct) and
[theft](law.md#witnesses-and-evidence) create events, with
`village.events.record(kind, actor, target, place, {npc id: knows who did it},
weight, detail)`. The last three are optional, and `add_witness` adds a
witness later (a discovery).

- **Who knows what** is kept with the event, per NPC: how (`witness`, `told`,
  `rumour` from another village, or `heard`, when it only heard that something
  happened; see [Witnesses and evidence](law.md#witnesses-and-evidence)), since when
  and from whom (`source`), and, apart from that, since when and from whom it
  knows **who did it**, if it does. A witness who did not see who it was can be
  told later.
- **Spread** runs every game hour, from each NPC who knows to the others, the
  earliest hop first, so the outcome depends on the game time alone. News goes
  first to the NPCs tied to the teller, as kin or a friend (`ties` in the
  [sheets](world-building.md#world-data)), then to the rest of the village, then to the
  villages named as its `neighbours`, where it stays a rumour. A teller who
  does not know who did it passes on only that it happened. The dead neither
  tell nor hear, and nobody is told of their own deed. An event can be held
  back, and an NPC can keep one to itself or to its friends (see
  [Conduct](law.md#conduct)).
- **The telling**: an NPC who was told of an event has its own version, blurred
  like a [rumour](#rumours). The village has it made **in the background when
  the news arrives**, one NPC at a time and never during a conversation, so the
  player does not wait for it. One that is missing (the request failed, or the
  player was quicker) is made in the NPC's next turn, as for a rumour; if that
  fails too, the event is left out of that turn. Who did it is never part of
  the telling: the engine adds it in fixed words ("You do not know who did
  it."), so blurring can't blame anyone. **Light news** (below weight 30: an
  insult, a kindness, a mild threat) is not blurred but passed on in the
  engine's plain words: it would cost a fast-tier request for each NPC who
  hears it.
- **News of a killing says that the victim is dead** (decided in #186). How, by
  whom and what else went on may be vague or wrong, but a player told of it
  must come away knowing that the person is dead: it is an engine fact that
  changes the village, and the NPC keeps its telling for good. A euphemism will
  do ("he met his end"); "something dreadful befell him" will not. A telling
  now and then loses it, so the engine adds it after the telling in fixed words
  ("Brannoc Ironvein is dead."), like who did it. **Measured** (Marta, two
  replies each): given a telling that leaves the death out, she said that
  someone had died in 6 of 12 conversations without those words, sometimes
  speaking of Brannoc as alive, and that he was dead in 12 of 12 with them.
  With tellings as they come: 19 of 20 without, 20 of 20 with.
- **In the prompt**: the events that matter most to the NPC, at most 4 and 600
  characters, each with its day, how the NPC knows, what happened and who did
  it. How much one matters is its weight, halved with every half-life, times
  how much the NPC cares. The section takes its room from the old talks (see
  the [prompt budget](runtime-ai.md#npc-turn-protocol)).
- **The numbers** are first guesses, at the top of `WorldEvents` (the two caps
  are in `NpcNews`):

| What | Value |
|---|---|
| Weights | killing 100, extortion 50, theft 40, threat 30, insult 10, kindness 10, [help](law.md#ways-back) to the village 20; a [hearing](law.md#the-council-hearing) 25 |
| A hop at weight 100 | 3 game hours to kin or a friend, 8 in the village, 72 to a neighbouring village; times √(100 / weight) |
| Least weight to leave the village | 30 |
| Half-life | 0.14 days per point of weight (a killing 14 days, an insult 1.4) |
| Faded, out of the prompt | below 5: a killing after 60 days, an insult after 1.4, for someone who knows those involved. Nobody passes it on after that |
| Care | 3 when it happened to the NPC, 2 when it is tied to those involved, 1 when it knows them, 0.5 otherwise |

- The log never drops an event, so that later issues can count them.

## Order of work

1. #114 Knowledge scopes (the prompt-scaling part): done.
2. #115 Lookups with a stalling line: done; #116 rumours: done.
3. #117 The event log and its spread: done.
4. #118 Conduct and reputation: done; #119 witnesses, evidence and theft: done.
5. #120 Suspicion: done.
6. #121 Law profiles and the authority's decision: done.
7. #122 The council hearing: done; #123 ways back: done.
