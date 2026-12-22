# Design

This is the overview of what this project is building. The decisions about each
concept are recorded in its own file under
[`docs/design/`](design/README.md), which has the index and the conventions.
The sections below that have not moved there yet (#249) are still the source of
truth for their concept, and are edited here. When a decision changes, update
the document that holds it in the same change that implements it. Questions that
are not yet settled are listed under [Open questions](#open-questions) and must
not be treated as decided.

How the player's character grows is recorded in its own document,
[`PROGRESSION.md`](PROGRESSION.md), which is the source of truth for it.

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
  `/bin/sh -c 'cd /usr && export CLAUDE_CODE_DISABLE_AUTO_MEMORY=1 && exec claude
  ... </dev/null'`, with `--output-format json --model <alias> --system-prompt
  <text> --tools "" --no-session-persistence --strict-mcp-config
  --setting-sources ""` (and `--json-schema` when a schema is given). Never
  `--bare`: it turns off the OAuth login of a Claude subscription.
- **The working dir is `/usr` for every player** (#188), because the CLI names
  it in every request and it can change the answers (below). Every Linux system
  has it, the game never writes to it, and only root can put a file in it or in
  `/`, its only parent. It used to be `user://ai_sandbox/`, which differs per
  player and sent their home path along. Measure again before changing it; `/`
  was tried first, and made the smart tier worse at one thing (replies to the
  same recorded request, Claude Code 2.1.353):

  | | `user://ai_sandbox` | `/usr` | `/` |
  |---|---|---|---|
  | Marta's quest offer names an unknown item, so it is rejected (#189) | 16 of 50 | 17 of 50 | 23 of 38 |
  | a craft judged a success has no item, so it fails (#190; since [fixed](#crafting)) | 8 of 20 | 9 of 20 | 7 of 20 |
  | a telling of Gearhaven is too exact, so it is asked for again | 2 of 10 | 2 of 10 | 0 of 10 |

  Dialogue is as fast as before: over 48 pairs of requests, one at a time, the
  first words came after a median 1.23 s in `/usr` and 1.22 s in
  `user://ai_sandbox`, and the whole reply after 3.63 s and 3.67 s.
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
- **Isolation findings** (Claude Code 2.1.353; #188 recorded the requests with
  a local server in place of the API and a scratch `CLAUDE_CONFIG_DIR`, and
  `tests/test_claude_cli_live.gd` repeats that with canary words, each with a
  control run that shows the CLI would have sent them):
  - A `CLAUDE.md` in the working dir or a parent, the user-level
    `~/.claude/CLAUDE.md`, and the hooks in user and project settings are all
    loaded by default, even with `--system-prompt`. `--setting-sources ""`
    stops them.
  - It does **not** stop the CLI's auto memory, which is kept per working dir
    (`~/.claude/projects/<dir>/memory/`): a player who had used Claude Code in
    the same directory would have had their own notes sent to every NPC.
    `CLAUDE_CODE_DISABLE_AUTO_MEMORY=1` stops it.
  - With `--tools ""` and `--strict-mcp-config` the request offers no tools,
    so the model has no access to files in `/usr` or anywhere else.
  - Without stdin redirected from `/dev/null`, `claude -p` waits 3 s for stdin
    on every call.
- **What the CLI adds to the prompt** (2.1.353, recorded with a local server in
  place of the API, #185): a line that it is a Claude agent before our system
  prompt, and after the user message an "# Environment" block with the working
  directory, platform, shell, OS version, some advice on files and `curl`, the
  model's name and today's date. None of the flags and variables tried leaves
  the block out (`--bare` was not, since it turns off the login), so a prompt
  must hold up whatever it says: end the user message with the task, not with
  the material.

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
places (the ids `walk_to` targets), the lore entries in its
[scopes](#knowledge-scopes), its faction, its own sheet, and its
relationships to the other NPCs and factions, what it carries now (its
[inventory](#items), as item ids, the ids `give_item` takes, with the name
where the id does not say it), who the player appears to be (their race and build, and their
name only once the NPC has learnt it; see
[Player character](#player-character)), what they wear and carry, who else is
within earshot and what they are known for ([Conduct](#conduct)), how far it
suspects them of something ([Suspicion](#suspicion)), what it
remembers of the player ([NPC memory](#npc-memory)),
what it knows of what has happened ([World events](#world-events)), and what
it knows of the player's [quests](#quests) (its own offer or quest under
way, with each objective's progress, and what other NPCs' quests send the
player to it for), plus the recent conversation lines. The
sheet's secrets are in the prompt, marked as guarded: the NPC does not reveal
them readily, but a player who earns its trust or coaxes cleverly may draw
them out. The prompt also tells the NPC that it knows only what is written
there and what comes with its own trade; asked about anything else, it says
so in character, or who might know.

A system prompt must stay under 14,000 characters
(`NpcPromptBuilder.CHAR_BUDGET`, about 3,500 tokens); a test holds every
authored NPC to it with no memory, with its memory filled to every cap, and
with its memory full and the busiest quest state on top (its own offer
waiting or the player on its quest, with the longest title and three
objectives, and every other NPC's quest sending the player to it). The
budget was 8,000 until the NPC memory came in (#13), then 12,000. Without
memory, the prompts of the four Mossbrook NPCs are 7,200 to 7,600 characters
(items, #14, added the item names to what an NPC owns and a line of lore,
about 120 characters), and the memory section is bounded by its caps to about
3,850, so a full prompt was at most about 11,400. **Quests (#16) raised it to
14,000**: the structured `offer_quest` format alone is about 770 characters,
and the quest section is bounded to about 1,100 (titles cut at 60, topics at
80, at most three lines about other NPCs' quests), which put the busiest
prompt at about 13,400. To keep the usual prompt small, the prompt lists
**only the actions available to the NPC now** (`accept_quest` only while it
has an offer waiting, `complete_quest` only while the player is on its
quest, `complete_objective` only while a quest sends the player to talk with
it, `offer_quest` only while the player is not on one of its quests), so an
NPC with no quest business sees about 8,300 characters without memory. The
alternative, squeezing quests into 12,000, would have meant cutting the
memory caps or the sheets, which the NPCs' character depends on. The player's
look and name (#55) add at most about 150 characters, which puts the busiest
prompt at about 13,550.

Raising the budget with each feature does not scale to a big world, so
since #114 a prompt carries only
[what the NPC would know](#knowledge-scopes). The lore bible shrank from
about 1,900 to about 1,200 characters, and each NPC got its own lore
instead. In the four Mossbrook NPCs' prompts (with every action listed,
nothing remembered and nothing named), that comes to:

| NPC | Before #114 | After |
|---|---|---|
| Brannoc | 8,431 | 8,182 |
| Elowen | 8,586 | 8,470 |
| Fizzwick | 8,471 | 8,259 |
| Marta | 8,146 | 7,892 |

The busiest prompt now also includes the most lore that can come up at once,
which adds up to about 450 characters: the largest is Elowen's, at 13,875
(13,544 before, without any). What counts most is that these sizes no longer grow
with the world: a test adds a far region and finds every Mossbrook prompt
byte-identical.

**Lookups (#115)** added the `lookup` action and the topics to look up, about
330 characters, and paid for them by cutting repeated wording (the `none`
action, which the prompt already says to send as `[]`; a second "stay in
character"; the quest section's reminder to complete an objective, which the
action says; shorter `offer_quest`, `remember` and `give_item` lines). The
budget did not move. The busiest prompts, and the second request of a
lookup turn in the same state with the longest entry looked up:

| NPC | Busiest before #115 | After | Answering after a lookup |
|---|---|---|---|
| Brannoc | 13,564 | 13,565 | 13,465 |
| Elowen | 13,875 | 13,874 | 13,764 |
| Fizzwick | 13,583 | 13,594 | 13,573 |
| Marta | 13,272 | 12,949 | 13,126 |

(Marta knows no scope in depth, so `lookup` is not listed for her.)

**Rumours (#116)** add at most about 380 characters when one comes up: the
NPC's telling (at most 280, taken from the same 500 characters as the lore in
full) and the section's title. Shorter wording of the reply format, the
`remember` and `offer_quest` lines and the memory and quest titles pays for
part of it, and the budget did not move. The busiest prompts, with the longest
telling in them (Fizzwick has no rumours):

| NPC | Busiest before #116 | After | Answering after a lookup |
|---|---|---|---|
| Brannoc | 13,565 | 13,603 | 13,355 |
| Elowen | 13,874 | 13,902 | 13,654 |
| Fizzwick | 13,594 | 13,484 | 13,463 |
| Marta | 12,949 | 12,985 | 13,016 |

**News (#117)** does not make a full prompt longer: the section "What has been
happening" (at most 600 characters, `NpcNews.MAX_CHARS`, and its title) takes
its room from the NPC's talks with the player word for word, of which the
prompt then shows that much less than 1,200 characters. What is on an NPC's
mind crowds out old small talk; its facts, its summary and the current
conversation are untouched. The busiest prompts, with the section full:

| NPC | Busiest before #117 | After | Answering after a lookup |
|---|---|---|---|
| Brannoc | 13,603 | 13,614 | 13,366 |
| Elowen | 13,902 | 13,905 | 13,657 |
| Fizzwick | 13,484 | 13,479 | 13,458 |
| Marta | 12,985 | 13,000 | 13,031 |

(The few characters of difference are in how whole lines fill the room.)

**Conduct (#118)** adds 410 to 450 characters that are always there: the
`conduct` and `will_tell` lines of the reply format, a line on giving in or
standing firm, and a sentence on pressure in each sheet. While an offer waits,
`offer_quest` is now described by its fields alone ("change the quest you
offered"), which saves about 450 in what was the busiest state; in a live check
Marta still changed her waiting offer correctly, three times out of three. The
player's situation (gear, who is in earshot, patterns and reputation; at most
about 425, with three others in earshot) takes its room from the old talks, like
the news. With both at their longest no old talks are left in the prompt; its
facts and summary stay. The budget did not move. The busiest state is now an NPC
with no offer waiting, which the test did not cover before:

| NPC | Busiest before #118 | After | Answering after a lookup |
|---|---|---|---|
| Brannoc | 13,614 | 13,621 | 13,373 |
| Elowen | 13,905 | 13,926 | 13,678 |
| Fizzwick | 13,484 | 13,537 | 13,516 |
| Marta | 13,000 | 13,047 | 13,078 |

**Evidence (#119)** shares the 600 characters of the news (at most 230 for one
event), so every NPC's busiest prompt is as long as it was. With the news and
the situation at their longest they grew by 22 characters, the longer title of
the news section, and stay below those (Elowen 13,898).

**Ids to fetch (#189).** `offer_quest` lists the id of every material and
ready-made good (about 210 characters), so that an NPC does not guess the id of
a thing it knows only by name. Before, Marta asked for a `glowcap_mushroom` in
17 of 50 offers, and the engine threw those away. With the ids, none of 20 live
offers was rejected (9 of Marta's task, 9 by the other three NPCs, 2 changing an
offer). Gear is not listed, to save room. It was paid for by writing the action's
JSON without spaces, by leaving out an owned item's name when its id says it, and
by cutting a line of Elowen's sheet that repeated her backstory. The budget did
not move:

| NPC | Busiest before #189 | After | Answering after a lookup |
|---|---|---|---|
| Brannoc | 13,621 | 13,739 | 13,491 |
| Elowen | 13,926 | 13,949 | 13,701 |
| Fizzwick | 13,537 | 13,654 | 13,633 |
| Marta | 13,047 | 13,175 | 13,206 |

**Suspicion (#120)** adds three things, only while there is something to
suspect the player of: the suspicion in words and the event's id, within the
600 characters of the news; up to about 180 characters on how the NPC deals with
the player, in their situation; and the `suspicion_delta` line of the reply
format (about 230). The last two also take their room from the old talks, and
what does not fit there **comes off the summary**, at most about 400 of its 1,000
characters, when the memory, the news and the situation are all at their longest.
So the budget did not move, and neither did the busiest prompts without news;
with all of it, they are:

| NPC | With the news and the situation, before #120 | After |
|---|---|---|
| Brannoc | 13,725 | 13,758 |
| Elowen | 13,921 | 13,956 |
| Fizzwick | 13,612 | 13,649 |
| Marta | 13,168 | 13,200 |

**The law (#121)** adds one line to the situation, at most about 150 characters
for someone who still talks with the player, only while something is in force. It
too takes its room from the old talks and then the summary. Under a trade ban the
line on suspicion no longer repeats that the NPC does not trade. An NPC that sends
the banished away has a longer line (about 260) and only two actions to list. With
Fizzwick on the council and the longest situation, the busiest prompts are 13,777
(Brannoc), 13,975 (Elowen), 13,770 (Fizzwick) and 13,219 characters (Marta).
**Elowen's has 25 characters left**: the next thing that is always in the prompt
has to be paid for.

**A hearing (#122)** adds the brief of [the hearing](#the-council-hearing), about
2,050 characters at its longest, and the line on the lean, only at a hearing. The
actions and quests that are left out there make room for it: with a full memory the
council's prompts are 13,086 (Marta) and 13,519 characters (Fizzwick).

**Ways back (#123)** adds the worst grievance (about 110 characters) and longer
lines on the law, at most about 260 for the go-between. Both take their room from
the old talks and then the summary. A penance under way beside another quest of the
same NPC's, or still to be offered beside one, adds more than that. So the builder
now has a last resort: a prompt that would be over the budget gives up old talks and
then summary until it fits. With everything at its longest at once, the summary
keeps at least 100 of its 1,000 characters.

**Response schema** (passed to the provider as JSON Schema):

```json
{
  "speech": "string",
  "mood": "neutral | happy | annoyed | angry | sad | afraid | curious",
  "attitude_delta": "number (optional)",
  "conduct": { "kind": "insult | threat | extortion | kindness", "severity": "1 to 3" },
  "will_tell": "no one | friends | everyone",
  "suspicion_delta": { "event": "event id", "delta": "-20 to 20" },
  "actions": [ { "type": "string", "...params": "..." } ]
}
```

`speech`, `mood` and `actions` are required. `attitude_delta` is how much the
exchange changed how the NPC feels about the player; the engine rounds it and
bounds it (see [NPC memory](#npc-memory)), and the prompt asks for a whole
number from -10 to 10. It is a number rather than an integer in the schema so
that a reply with `2.5` is not thrown away whole. `conduct` and `will_tell` are
optional too: how the player treated the NPC, and whom it means to tell (see
[Conduct](#conduct)). So is `suspicion_delta`: how the player's account of
something moved the NPC's suspicion of them (see [Suspicion](#suspicion)); the
prompt asks for it only while there is a matter it can be about. At
[a hearing](#the-council-hearing) the schema also requires a `lean`: `acquit`,
`mild` or `harsh`. An action's
params are sibling keys of its
`type`. They are deliberately **not** in the schema: each action's validator
checks its own params, so one bad action is dropped on its own instead of
failing the whole reply. For the same reason the schema passed to the provider
leaves `conduct`, `will_tell` and `suspicion_delta` open, and the engine checks
them (`NpcConduct`, `NpcSuspicion`).

**Starting actions** (`NpcActionRegistry`; each type registers a validator and
an apply function):

| Type          | Params                                          |
|---------------|-------------------------------------------------|
| `none`        | none                                            |
| `refuse`      | `reason` (string)                               |
| `end_conversation` | none: the NPC will not talk further        |
| `remember`    | `fact` (string, 1–140 characters): a fact about the player to keep for good |
| `lookup`      | `topic` (an entry's id, name or alias): think back on something the NPC knows in depth; see [Lookups](#lookups) |
| `walk_to`     | `target` (a named place id)                     |
| `give_item`   | `item_id` (string), `count` (whole number ≥ 1, default 1) |
| `offer_quest` | `title`, `description` (strings), `objectives` (1–3), `reward`: see [Quests](#quests) |
| `accept_quest` | `quest_id` (optional): the player agreed in words to the NPC's offer |
| `complete_objective` | `quest_id`: the player had the talk another NPC's quest sent them for |
| `complete_quest` | `quest_id`: the player did all the NPC's quest asked; the reward is given |

Validation first checks the params' shape, then asks `NpcWorldHooks` whether
the world allows it (does this place exist, does the NPC own this item). In
the village, `VillageWorldHooks` (from the village's `NpcSpawner`) answers
`walk_to`: the target must be a place the map has a marker for, and an
accepted `walk_to` becomes a goal on the NPC's body (see
[NPCs in the village](#npcs-in-the-village)). It answers `give_item` too: the
NPC must carry at least `count` of the item and the player's pack must have
room for them; otherwise the action is dropped with the reason ("Marta
Hollyhock has no "ember_shard"", "… has only 4 "bread", not 50", "the
player's pack is full"). An NPC that [suspects](#suspicion) the player strongly
gives them nothing at all, unless they threatened it. An accepted `give_item`
moves the items from the
NPC's inventory into the player's at once (see [Items](#items)). The quest
actions are checked and applied by the village's `QuestLog` (see
[Quests](#quests)). Where there is no map (the plain `NpcWorldHooks`, which
the debug chat uses), `walk_to`, `give_item` and the quest actions are
answered "not supported yet" and dropped. `end_conversation` changes no
game state: the conversation UI closes when it is accepted. `remember` adds
a core fact to the NPC's memory; it is rejected when the fact is not a
string, is blank or longer than 140 characters, is one the NPC holds
already, or the memory is full (see [NPC memory](#npc-memory)), and where
there is no memory (the debug chat). `lookup` is rejected unless the topic
is in the NPC's own scopes at deep or common depth, and is listed only for an
NPC that knows a scope in depth; an accepted one makes the turn take a second
request (see [Lookups](#lookups)). Unknown action
types are dropped too. Every dropped action is logged with its reason and never applied.

A turn's result is the speech, the mood, the accepted actions and the rejected
actions with their reasons; after a lookup also the stalling line that came
before the speech. A provider error, a timeout, a malformed or
off-schema reply, or a blank `speech` never crashes: the turn falls back to a
narration line such as "Fizzwick seems lost in thought." So does a reply whose
speech is **out of character**, the model speaking as itself ("As an AI…", "this
roleplay"; `NpcBrain.OUT_OF_CHARACTER`), as it may under a dark threat: none of
its actions or conduct apply. Only phrases nobody in the world would say count,
so an NPC can still refuse in its own words.

The debug scene `scenes/debug/npc_chat_debug.tscn` is the CLI bridge proof
(see [First milestone](#first-milestone)): free-text chat with any NPC from
the world data, picked in a dropdown, switchable between the fake and the
Claude CLI provider, with a spinner that keeps turning while a request runs.

## Real-time world, slow brain

- The world runs in **real time**. An NPC's moment-to-moment behaviour is
  ordinary game AI: navmesh movement, schedules, simple behaviours.
- The LLM sets **goals**. It is consulted only at meaningful moments:
  - when the player talks to the NPC;
  - when a notable event happens near the NPC.

  What an NPC does when idle needs no LLM: see
  [NPCs](design/npcs.md#idle-behaviour-needs-no-llm).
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
  ambient light dim, and so do the [fill lights](#settings) of global
  illumination.
- **Bodies** (#41): the village's `NpcSpawner` puts one `Npc`
  (`scenes/npc/npc.tscn`, a `CharacterBody3D`) at each NPC's spawn, and
  `NpcBody` builds its model, so each NPC looks different:
  - An NPC whose sheet has a `body` is on the player's
    [base-body system](#player-character): a fresh base body puts on the
    [gear](#gear) of the body's `equipment` (`Npc.equipment`, an
    `Equipment` filled by `Equipment.from_entries`, in each item's colours),
    is shaped to the body's `CharacterAppearance` and is baked with its gear,
    like the player's. Its walk plays at the speed that keeps the feet on
    the ground for its legs, as the player's does, and its nameplate floats
    0.35 m over its head, its head piece or its hair, whatever its height
    (a held weapon and hidden hair do not count). Marta (human), Elowen
    (elf) and Brannoc (dwarf) are.
  - An NPC without one (or whose `body` cannot be read) gets the KayKit
    model its sheet's `model` names (Knight by default), with the model's
    weapons and shields hidden. Fizzwick, a gnome, is: gnome is not a
    decided race (see [Open questions](#open-questions)).
  - A sheet's `body.equipment` may fill the `weapon` slot like any other
    slot (#69); most villagers leave it empty for now. A worn weapon is held
    in the right hand and carried as the player carries one when not
    fighting: the hand closed round the handle, pointing down along the leg,
    in the item's colours (see [Gear](#gear)). A staff is carried upright
    instead, like a walking staff (#70). There is no stowed state: a worn
    weapon is always shown in the hand. Brannoc carries his smith's hammer,
    and Elowen her leaf-carved staff.
  - Worn gear is not in the NPC's `inventory`, so `give_item` cannot give
    it (whether it should is an [open question](#open-questions)).
  - The NPC bodies are outside the map's areas, so they are not baked into
    the navigation mesh.
- **Schedules**: an NPC walks (2 m/s on the base body, scaled by its legs:
  see [Movement speed per body](#player-character)) along a navigation path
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
  its name. Using it opens the [conversation](#conversation): the NPC stops
  and faces the player until the conversation ends (or the player ends up
  more than 4 m away), then goes back to its schedule.
- **Near the player**: a nameplate (`NpcNameplate`) shows over an NPC's
  head within 10 m of the player: the name in Cinzel (`title-md`, in
  `accent-text`) and the sheet's role under it in the flavour style, both
  with a dark outline to read over the world. `Npc.distance_to_player()` and
  `NpcSpawner.npcs_near_player(radius)` are cheap, for picking the NPCs that
  get LLM time.

![Talking to Marta at the well, the tavern in the evening and the smithy at night](images/village_npcs.jpg)
![Brannoc, Marta and Elowen on their base bodies next to Fizzwick on KayKit, a conversation with each, and Elowen standing and walking with her staff (tests/test_npc_bodies_village.gd)](images/npc_bodies.jpg)

## Conversation

- The player types **free text** to NPCs. There are no dialogue-option menus.
- **UI**: `Conversation` (`scenes/ui/conversation.tscn`, one per village)
  opens when the player uses an NPC's "Talk to <name>". It is the design
  system's Dialogue (see [UI](#ui)): a framed panel docked at the bottom
  centre, at most 960 px wide, with the world visible above it. On the left
  the NPC's portrait in a riveted porthole; on the right a brass nameplate
  (name and role), the NPC's mood in words beside it, the player's last line
  (small, muted), the NPC's line (`body-lg`), what just happened in italics
  under it ("Marta Hollyhock gives you Bread."), and the free-text field
  ("Say something in your own words…") with a Speak button. One line at a
  time: the whole conversation, in order, is in the modal **History**
  window (the History button; Esc closes the window, not the conversation).
  There are no choices to pick from. Enter or Speak sends; Esc closes.
  While it is open the player's controls are taken
  (typing does not walk), the mouse is freed, the camera swings 30° round the
  player so the NPC is in view, and the game clock is paused (see
  [Real-time world, slow brain](#real-time-world-slow-brain)).
- **Turn flow**: each message is one `NpcBrain` turn on the smart tier, with
  the NPC's context from the world data. Until the reply starts the NPC's
  line is the three-dot thinking indicator ("Marta is thinking"; the dots
  stand still with reduced motion) and the field and buttons are disabled;
  the speech then **streams** into the line as it arrives, and the NPC plays
  its talk gesture. The mood is shown when the turn is done.
  Accepted actions are applied through the action registry with the village's
  world hooks; a `walk_to` becomes a goal the NPC walks to once the
  conversation is over, and a `give_item` puts the items in the player's
  pack at once, told under the line and in the history ("Elowen
  Thistlewood gives you Healing salve."). Rejected actions go to the debug
  console only.
- **A turn with a [lookup](#lookups)** has two lines. The NPC's stalling line
  streams in as any reply does and stays to be read, with the thinking
  indicator back under it while the second request runs; the answer then
  streams in its place. Both lines are in the History window. The field stays
  disabled until the answer is done.
- **Quests**: an accepted `offer_quest` shows a **quest card** in the panel,
  a `BvParchment` (title, "Offered by <giver>", description and reward,
  objectives), with **Accept** (brass) and **Decline** (ghost) under it, off
  the parchment; the buttons are disabled while the NPC is thinking. Opening
  a conversation and every turn hand over what active quests have the
  player bring to that NPC; `accept_quest`, `complete_objective` and
  `complete_quest` are each told under the line and in the history (see
  [Quests](#quests)).
- **Giving** (#123): the Give button, beside Speak, opens a modal window with the
  player's pack (`BvList`); Give hands the NPC one of the selected thing
  (`Village.give_gift`), told under the line. See [Ways back](#ways-back).
- **A hearing** (#122; see [The council hearing](#the-council-hearing)) is the one
  conversation with several NPCs, in the same panel. **One speaks per turn, chosen
  by the engine**: the porthole, nameplate and mood turn to that one as soon as the
  player has spoken, and the History window names everyone. It has no quests. After
  the last answer the others' closing words and the verdict show, and the panel
  stays up until the player closes it. Closing it earlier is leaving the hearing.
- **Portraits** (`NpcPortrait`): `assets/mossbrook_portraits/<npc_id>.png`,
  264 px square busts on the porthole's dark ground, rendered from each
  NPC's own model, built by `NpcBody` as the village builds it (a
  base-body NPC's bust is cut higher, as its head is smaller for its body
  than a KayKit model's), by `tools/render_npc_portraits.gd` (it needs a real
  renderer: `xvfb-run -a godot --path . -s tools/render_npc_portraits.gd --
  --only <npc_id>`). It renders only the portraits it is given (see
  [Asset lifecycle](#asset-lifecycle)), so a new NPC's portrait doesn't
  churn the others'; one rendered alone was checked to come out the same
  as in a run that drew others first (#73, which absorbed #68).
  An NPC without one gets `silhouette.png`. Painted portraits are a later
  art task.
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
  later refer to words the player never saw. The same holds during a lookup:
  closed after the stalling line, the stall is remembered and the answer is
  not; closed before it, the second request is not made at all.
- **Failure**: on a provider error or timeout the NPC's fallback line ("Marta
  Hollyhock seems lost in thought.") is shown and the message is put back in
  the input, so Enter tries again. When the second request of a lookup turn
  fails, the fallback line follows the stalling line in the same way. The game
  never waits on the AI.

![Talking to Marta at the tavern: her reply streams in](images/village_conversation.jpg)

![The History window: the whole conversation, in order](images/conversation_history.jpg)

## NPC memory

NPCs remember the player across sessions; their memory is persisted in
[save files](#save-files), one file per NPC. Each `Npc` in the village holds
an `NpcMemory` (`scripts/npc/npc_memory.gd`). Memory has three layers:

1. **Recent**: the last interactions, kept verbatim. Every exchange of a
   conversation (the player's line and the NPC's speech) is added with the
   game time it happened at (`{"speaker", "text", "day", "time"}`); a turn
   with a [lookup](#lookups) adds the stall and the answer as two lines of the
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
   [extortion](#conduct) is over, whether the NPC gave in (and what it handed
   over) or stood firm.

It also keeps the NPC's **grievances** (#123; `NpcGrievances`,
`scripts/npc/npc_grievances.gd`): what the player did to it or to someone it cares
about, each `{"about": event id, "what", "base", "deeds", "day", "time"}`. The
lowest of their ceilings is the best the NPC can feel about the player:
`attitude_delta` and the mood move the attitude only below it, and a new grievance
takes a higher attitude down to it at once. Neither words, time nor compaction
touch them; see [Ways back](#ways-back) for where the ceilings lie and what raises
them. A grievance that is made up for is kept, so that it does not come back. The
**gifts** that counted are remembered too (`{"id", "day"}`). A save from before
#123 has neither, and needs no migration: the NPC takes up what it knows of from
the [event log](#world-events).

Beside these, the memory keeps the NPC's **tellings**: what it knows only by
hearsay, in the words it tells it in (`{"id", "telling", "day", "time"}`; see
[Rumours](#rumours)). They are not about the player, so compaction leaves them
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
[prompt budget](#npc-turn-protocol)).

**Entry format.** A line or a fact may carry an optional `source` (an NPC
id): who it was heard from, when it was not first-hand. Nothing sets it yet;
it is there so that gossip about the player fits in without a save migration.

**Gossip**: NPCs pass on news of what happens in the world, each with its
`source`. It is blurred on the way; this is a feature, not a bug. Who knows
what is not in the NPC's memory but in the [event log](#world-events); the
memory holds only how the NPC tells it (a telling, under `event:<event id>`).

## Knowledge, events and the law

**Decided (2026-12-15, #113).** Built so far: the
[knowledge scopes](#knowledge-scopes) (#114), [lookups](#lookups) (#115),
[rumours](#rumours) of far places (#116), the log of
[world events](#world-events) with its spread (#117),
[conduct](#conduct) in conversation (#118),
[witnesses and evidence](#witnesses-and-evidence) with theft (#119),
[suspicion](#suspicion) (#120), [the law](#the-law) (#121),
[the council hearing](#the-council-hearing) (#122), and
[the ways back](#ways-back) (#123). That is all of it; the issues are listed under
[Order of work](#order-of-work) below.

The world is meant to grow far beyond Mossbrook. Before #114 every NPC prompt
carried the whole lore bible and the NPC's whole village, and each feature
raised the budget (8,000 → 12,000 → 14,000 characters; crafting 9,000 →
12,000). That does not scale to a big world. So prompts carry **what is
relevant, not everything**, and an NPC's knowledge is **local by design**.
This section also decides what NPCs learn of what happens in the world, and
what the law does about it.

### Knowledge scopes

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
is described in [World data](#world-data)):

- An entry's depth for an NPC comes from the scopes they share. When several
  do, **common wins**, then deep, then rumour: what is everyday knowledge in
  one scope needs no lookup because another holds it deeply. An entry that
  shares no scope with the NPC is never in its prompt.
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

### Lookups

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

### Rumours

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
- The telling is kept in the [memory](#npc-memory), under an id. A blur that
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
  [Runtime AI providers](#runtime-ai-providers)): 0 of 20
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

### Crafting in several steps

- Crafting may take **more than one request**: unlike a conversation, extra
  time there does not matter, as long as the panel shows that work is under
  way (it does: "The bench whirs and clanks…" with the thinking dots). When
  the base types outgrow the [crafting budget](#crafting), a first step
  narrows them to a family before the judgement.

### World events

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
  [NPC memory](#npc-memory)). There are no model conversations between
  NPCs.
- **In the prompt**, "What has been happening": the top few events by
  weight, recency and how much this NPC cares, bounded like the memory
  layers. A death stays near the top for weeks; an insult fades in days.
- **The player can get away with things**: an NPC knows of a crime only
  through witnesses, evidence or what it was told.

**As built** (#117; `WorldEvents`, `scripts/world/world_events.gd`, and
`NpcNews`, `scripts/npc/npc_news.gd`). [Conduct](#conduct) and
[theft](#witnesses-and-evidence) create events, with
`village.events.record(kind, actor, target, place, {npc id: knows who did it},
weight, detail)`. The last three are optional, and `add_witness` adds a
witness later (a discovery).

- **Who knows what** is kept with the event, per NPC: how (`witness`, `told`,
  `rumour` from another village, or `heard`, when it only heard that something
  happened; see [Witnesses and evidence](#witnesses-and-evidence)), since when
  and from whom (`source`), and, apart from that, since when and from whom it
  knows **who did it**, if it does. A witness who did not see who it was can be
  told later.
- **Spread** runs every game hour, from each NPC who knows to the others, the
  earliest hop first, so the outcome depends on the game time alone. News goes
  first to the NPCs tied to the teller, as kin or a friend (`ties` in the
  [sheets](#world-data)), then to the rest of the village, then to the
  villages named as its `neighbours`, where it stays a rumour. A teller who
  does not know who did it passes on only that it happened. The dead neither
  tell nor hear, and nobody is told of their own deed. An event can be held
  back, and an NPC can keep one to itself or to its friends (see
  [Conduct](#conduct)).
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
  the [prompt budget](#npc-turn-protocol)).
- **The numbers** are first guesses, at the top of `WorldEvents` (the two caps
  are in `NpcNews`):

| What | Value |
|---|---|
| Weights | killing 100, extortion 50, theft 40, threat 30, insult 10, kindness 10, [help](#ways-back) to the village 20; a [hearing](#the-council-hearing) 25 |
| A hop at weight 100 | 3 game hours to kin or a friend, 8 in the village, 72 to a neighbouring village; times √(100 / weight) |
| Least weight to leave the village | 30 |
| Half-life | 0.14 days per point of weight (a killing 14 days, an insult 1.4) |
| Faded, out of the prompt | below 5: a killing after 60 days, an insult after 1.4, for someone who knows those involved. Nobody passes it on after that |
| Care | 3 when it happened to the NPC, 2 when it is tied to those involved, 1 when it knows them, 0.5 otherwise |

- The log never drops an event, so that later issues can count them.

### Witnesses and evidence

**As built** (#119; `Witnesses`, `scripts/world/witnesses.gd`, one per village;
what it finds goes in the event log). It follows the principles under
[World events](#world-events): distance, a free line of sight and daylight, with
no vision cones and no stealth. People do not block a line of sight; buildings,
trees and hills do.

- **Theft** is the first crime. Taking [owned goods](#items) records a `theft`,
  at the place nearest to them. What is taken from the same owner at the same
  place within a game hour, in the same clothes, is one theft ("Taken: Iron
  sword x1, Horseshoe x2.").
- **At that moment** each NPC perceives the player in one of four ways:
  **clearly** (it knows who did it), **dimly**, from afar or in the dark (it
  knows only what they looked like), by **hearing** it (it knows that something
  went on there, not even what) or not at all. In the dark nobody sees more than
  looks, however close. Lamps do not count as light yet.
- **What they looked like** is `NpcPromptBuilder`'s `looks_text` and `gear_text`
  at the time of the theft: race, build, what they wore and carried. It is kept
  with the event and passed on with the news like who did it, as the engine's
  own words. The prompt gives it beside the player's look now, so changing
  clothes helps. How well the two fit counts towards the NPC's
  [suspicion](#suspicion).
- **Discovery**: an NPC who comes within 5 m of the empty spot and can see it,
  and does not know of the theft yet, finds out that it happened. Any NPC
  notices, not only the owner. That starts the spread.
- **"Seen nearby"**: an NPC who sees the player within 12 m of a place remembers
  that for two days, clearly or dimly. When it knows of a theft there (found
  out or told) from at most two hours before or after, its prompt adds "Around
  then you saw the player you are talking to near there."; until then it says
  nothing of it. A sighting that counts is kept as long as the theft matters. It
  is the NPC's own, and not passed on.
- **Stolen goods** the player wears are recognised within 5 m by their owner,
  who learns of the theft by it if need be, and by anyone who knows of the
  theft. What is in the pack is not seen. Goods handed over for a quest are
  seen too (`QuestLog.item_handed_over`). There is no trade yet; it will call
  the same `WorldEvents.find_stolen` when an item is offered for sale.
- **None of the evidence says who did it.** "You do not know who did it." stays,
  with the evidence after it and how far the NPC [suspects](#suspicion) the
  player, and the prompt has it name nobody as the thief. All that shares the news
  section's 600 characters (at most 257 for one event, who did it included; the
  looks are cut first).
- **Cost**: no request of its own. The NPCs look round once a second and when a
  conversation opens.
- **Measured** (Sonnet, Brannoc greeted by an elf in a leather jerkin after his
  sword went, four times each): having seen it, he accused the player three
  times and once asked pointedly; knowing only the looks, he remarked on the
  likeness every time; when the thief had worn a breastplate he only asked, and
  twice said that the player wore something else; not knowing of it, he never
  mentioned it.

| What | Value |
|---|---|
| Seen clearly | within 15 m, in daylight of 0.3 or more (`SunCycle.daylight`, 0 to 1: roughly sunrise to sunset) |
| Seen dimly | within 40 m by day, 15 m in the dark |
| Heard | within earshot, 12 m, through walls |
| An empty spot or stolen goods noticed | within 5 m |
| Seen near a place | within 12 m of it; kept 48 hours, counts up to 2 hours before or after |
| A noise | matters as little as an insult (weight 10) |

They are first guesses, at the top of `WorldEvents` with the others.

### Suspicion

- Each NPC holds a **suspicion** of the player per event, fed by evidence,
  descriptions that fit, what it was told, and reputation. Confronted, the
  player can lie, deflect or blame someone else: the reply may carry a
  `suspicion_delta`, judged against what the NPC knows, and bounded by the
  engine like `attitude_delta`.
- Past thresholds, the NPC **refuses to trade**, **confronts** the player,
  and, unless too afraid, **reports** to the authority.

**As built** (#120; `NpcSuspicion`, `scripts/npc/npc_suspicion.gd`; what it goes
by is kept with the NPC's knowledge of the event):

- **The number** goes from 0 to 100, per NPC and event, for events of weight 30
  or more that are not good deeds, as long as they matter to the NPC (see
  [World events](#world-events)). An NPC that **saw** the player do it is
  certain, at 100, and nothing said changes that. Otherwise it is the sum of its
  evidence and of what talk did to it, at most 99, so a matching description
  never weighs as much as seeing them clearly. An NPC that knows somebody else
  did it, or only heard a noise, suspects nobody.
- **A description** counts as far as the player fits it: not at all with another
  race or build; with those the same, from 0.4 in wholly other clothes to 1 in
  the same gear. The engine compares when the NPC sees the player clearly or
  talks to them, and the NPC keeps the best fit it has seen: changing clothes
  helps only before that.
- **Being told** that it was the player counts for less than seeing it, and the
  prompt names who said so ("…did it, says Ada."), so the player can deny it. Any
  other suspicion stays the NPC's own: only the engine's facts travel.
- **In the prompt**, after the evidence in "What has been happening": "You half
  suspect the player, but are not sure. [event_3]". The id is what a
  `suspicion_delta` names.
- **Talk**: `{"event", "delta"}` in a reply, rounded and bounded to ±20, for an
  event the NPC knows of and is not certain about; one that is not as it should be
  is dropped on its own. All talk about one event moves it by at most 50 either
  way: the stolen goods stay evidence, whatever is said. In a
  [lookup](#lookups) turn the answer's delta counts, or else the stall's.
- **From 50** the NPC **does not trade**: its `give_item` is dropped, and the
  prompt says so. There are no prices yet and the engine cannot tell a gift from a
  sale, so it gives nothing at all. Quests, with their rewards, go on as usual. A
  threat or extortion in the same conversation lifts the block, since what an NPC
  hands over under threat is for its personality to decide.
- **From 75** it **confronts** the player: in their next conversation the prompt
  has it bring the matter up before anything else. It answers the player's first
  words with it; it does not speak first. It does so once, and again only when
  talk had lowered its suspicion below 75 and it has come back.
- **From 75** it also **reports** them, once for each event, at the next full
  game hour that the player is out of its earshot, whether or not they have talked.
  It does not when it is **too afraid**: the `will_tell` of a conversation in which
  the player threatened it ([Conduct](#conduct)) goes for all it suspects them of
  from 50 on, and only an NPC that tells everyone reports.
- **A report** is an event of the kind `report`, from the NPC, in its village,
  with the event it is about (`about`), how sure it was (`suspicion`) and why
  (`detail`). No NPC knows of it, so it neither spreads nor shows in a prompt,
  except that whoever made it knows ("You have reported it."). Whoever keeps
  [the law](#the-law) acts on it, if it is a crime there.
- **What is paid for is over** (#123): once the player has settled a case with the
  law, who lives there no longer refuses them trade, confronts or reports them for
  that event, and the prompt says "They have paid for it." See
  [Ways back](#ways-back).
- **Cost**: no request of its own.
- **Measured** (Sonnet, Marta, who saw someone who looked like the player at
  Brannoc's rack, so at 40; three conversations each): a plausible alibi that she
  can check moved her by -8, -5 and -5, and a clumsy lie that knew of the sword
  before she had told of it by +12, +18 and +18.

| What | Value |
|---|---|
| Stolen goods seen on the player | 75 |
| Told that it was them | 60; as a rumour from another village 40 |
| They fit the description | up to 40 |
| Seen near there around then | 15 clearly; dimly, and without a description, up to 15, as far as they fit |
| A bad name in the village | 10 |
| One reply, all talk | ±20, ±50 |
| Does not trade, confronts and reports | from 50, from 75 |

They are first guesses, at the top of `NpcSuspicion`.

### Conduct

- Bullying and threats happen in conversation, so the model tags them: a
  reply may carry a **`conduct`** (`insult`, `threat`, `extortion`,
  `kindness`…, with a severity). The engine records it as an event;
  bystanders within earshot know it first-hand.
- Repeated conduct becomes a **pattern** the NPC holds against the player,
  and a place's **reputation** of the player is one line in every prompt
  there.
- **Extortion can work**: the NPC may hand things over (`give_item`). The
  engine gives the model the facts (the player armed, how dangerous they
  look, who is nearby, what the NPC has heard of them), but **courage is
  not a number**: the sheet's personality text decides, so the player
  cannot know in advance who folds. Every sheet has a line or two on how
  the NPC takes pressure. Folding or standing firm becomes a core fact, so
  the NPC is consistent. An NPC may **give in now and tell later**,
  depending on its fear.
- A reply that breaks character under a dark threat falls back like a
  provider error.

**As built** (#118; `NpcConduct`, `scripts/npc/npc_conduct.gd`, one per
conversation, held by the `NpcBrain`):

- **The tag**: at most one `conduct` a turn, a kind and a severity (rounded and
  bounded to 1–3; 2 when left out). One that is not as it should be is dropped
  on its own. In a [lookup](#lookups) turn the answer's counts, or the stall's
  when the answer has none. A turn that falls back records nothing.
- **The event**: at the place nearest to the NPC, with the NPC and every NPC
  within **earshot** (12 m, through walls; `WorldEvents.EARSHOT`,
  `NpcSpawner.npcs_within`) as first-hand witnesses who know it was the player.
  The same kind again in the same conversation is the same event, which
  happened once more ("Brannoc was insulted (3 times)") and weighs as much as
  the worst time, so a quarrel is one piece of news, not five.
- **Patterns** are counted from the log, over all conversations: three insults
  ("They keep picking on you."), three threats or extortions, or three
  kindnesses.
- **Reputation**: "People in Mossbrook say they bully folk." is in the prompt of
  everyone who lives there, once **half of the living there know** of deeds of
  the player's that weigh 20 or more together, [help](#ways-back) to the village
  set off against the bad. Kindnesses count only for a player who has nothing left
  to make up for. It names the kind that weighs most. Thefts and killings count too.
  Neither patterns nor reputation wear off with time (see
  [Ways back](#ways-back)).
- **The facts under threat**: what the player wears and whether they are armed,
  "They look dangerous" from 10 points of damage and defense together, and who is
  within earshot, friends and kin marked. Who has authority shows from the
  roles in the NPC's relationships.
- **Giving in** is a `give_item` after the extortion in the same conversation.
  What was handed over, or that nothing was, goes in the event. The core fact is
  written when the conversation is over, not at once: told "you stood firm"
  halfway, an NPC would not waver any more.
- **Telling**: a threat or extortion is **held back** until the player is out of
  the NPC's earshot (checked every game hour), and spreads from then. The NPC
  says whom it will tell with `will_tell`, `no one`, `friends` (those it is
  tied to) or `everyone`, in any reply after the threat; the last one counts,
  and without one it tells everyone. It binds only the NPC: bystanders and the
  friends it told talk as usual.
- **Cost**: no request of its own. A threat or extortion costs one fast-tier
  request for each NPC who hears of it, for its telling; an insult or a
  kindness none.
- **Measured** (Sonnet, Marta threatened with a sword over her bread, four
  conversations each): written meek she gave in 4 times out of 4, written
  stubborn 0 out of 4, and all 8 were tagged.

| What | Value |
|---|---|
| Severity 1, 2, 3 | 0.5, 1, 1.5 times the kind's weight, so a mild insult is never passed on |
| Earshot | 12 m |
| A pattern | 3 times |
| Reputation | half of the village knows, weight 20 |
| Looks dangerous | damage and defense of 10 |

### The law

- **A law profile per settlement**, in the places data: who enforces it
  (a council, a reeve, a city watch, or nobody), which acts are crimes
  there and how heavy, the penalties it can use, and the **petition route**
  for a banished player (a go-between outside, or a letter).
- **Mossbrook**: the village council, which meets in The Tipsy Kettle;
  Marta sits on it.
- A **report** reaches the authority, which picks a penalty from the
  profile's list (an enum: `dismiss`, `watch`, `summon`, `restitution`,
  `fine`, `trade_ban`, `banish`, `call_watch`), with its reasons. The
  engine validates the pick and applies it. Villages lean on restitution;
  prisons are a city thing.
- **The council hearing**: a summoned player stands before the council,
  each member knowing only what reached them, and can argue, lie or accuse
  someone else. Each member's reply carries a lean; the engine tallies the
  verdict.
- **Jurisdiction**: a crime is known per place; elsewhere it is a rumour,
  unless someone carries it.
- **Combat** is planned but not designed (see
  [Open questions](#open-questions)). Arrest, resisting, the watch, and
  kin taking revenge where the law does nothing all wait for it; the first
  version uses only penalties that need no fighting.

**As built** (#121; `LawBook`, `scripts/world/law_book.gd`, one per village map;
the profiles are the `law` of each village, see [World data](#world-data)):

- **Who**: in Mossbrook the council is **Marta and Fizzwick**. Brannoc, who buys
  the council's drinks and has shown it his map, and Elowen, who wants to turn its
  vote, stand before it rather than sit on it. Elowen, who no longer sets foot in
  the tavern, is the **go-between** for the banished, at the forest edge.
- **A case**: every game hour the new [reports](#suspicion) go to whoever keeps
  the law where the reporter lives. The first one of an event opens a case; later
  ones join it and do not change what was decided. A report comes to nothing when
  the event is no crime there, when it **happened elsewhere**, or when nobody keeps
  the law.
- **The decision** takes one smart-tier request, made in the background, one at a
  time and never while a conversation is open. The authority speaks with one
  voice. It gets its members and its `manner`, what is a crime there and how heavy,
  and what the reports say: who reports it, whether they are certain and why, how
  much of what was taken is back, the player's reputation there and the last three
  decisions. It does **not** get who really did it. The reply is
  `{"penalty", "reasons"}`, the penalty an enum of exactly the profile's. A request
  that fails, or a pick the engine rejects, leaves the case open for the next hour.
  **`arrest` is reserved** until there is combat: the world data may not name it,
  and the engine rejects it even if it did.
- **In force** means decided and not yet settled. Time settles nothing. Everyone
  who lives there has the gravest one in their prompt, and people elsewhere know
  nothing of it.

| Penalty | What the engine does | Settled |
|---|---|---|
| `dismiss` | nothing | at once |
| `watch` | the villagers know to keep an eye on the player, who is not told | by any quest done for a member |
| `summon` | an order to answer for it at the authority's seat | at the end of [the hearing](#the-council-hearing), whose verdict takes its place |
| `restitution` | an order to bring what is still gone to whom it was taken from, or its equivalent in the goods fines are paid in; for a crime that took nothing, the equivalent. What the dead are owed goes to the authority | once handed over |
| `fine` | an order to pay the first member | once handed over |
| `trade_ban` | who lives there hands nothing over: `give_item` is dropped, as for [suspicion](#suspicion) | by [penance](#ways-back) for a member |
| `banish` | the same, and who lives there only tells the player to leave: the prompt says so, every other action is dropped, and the conversation ends after that one reply. The go-between hears them out, at the place of the petition only | by [penance](#ways-back) for the go-between |
| `call_watch` | the case goes to the watch of a neighbouring village, which decides it by its own law. Mossbrook has no such neighbour, so it cannot | at once |

- **An order** is a [quest](#quests) that nobody offered. The player learns of it
  by a toast, "By order of the village council", and reads the council's reasons
  in the Journal; of a ban or a banishment a toast tells them, with the way back.
- **There is no money in the world**, so a fine is paid **in goods**: in
  Mossbrook one oak branch, for the road and the fires, for every 5 points of the
  crime's weight, at most 10. A theft (40) costs 8. If a currency comes, only the
  profile's `fine` and `LawBook`'s payment change.
- **Giving back** is kept with the theft (`WorldEvents.give_back`), for any
  quest or order that brings stolen goods to their owner. An order takes the
  stolen goods before others like them, and takes no equivalent while the player
  still wears what is wanted back. Stolen goods given back by hand, with the Give
  button, count towards the order for that theft (`LawBook.give_back`): it asks
  for one less, and for proportionally less of the equivalent (#194).
- **Threats** go before the law, as they do before suspicion: an NPC the player
  threatens in that conversation may give in, and talks on.
- **Measured** (Sonnet, three decisions each): for one horseshoe, seen taken by
  Brannoc and given back since, the council dismissed it every time; for his iron
  sword, seen taken and still gone, it ordered restitution every time.

### The council hearing

**As built** (#122; `Hearing`, `scripts/world/hearing.gd`; the village opens it, the
[Conversation](#conversation) shows it, and `LawBook.pronounce` makes the verdict):

- **It opens by itself** when the player comes within 6 m of the authority's seat
  with a summons to answer. Members who are elsewhere are sent for (a `walk_to`
  goal) and a toast asks the player to wait; it opens once all who are alive are
  there. Coming is not enough to settle the summons: the order in the Journal
  ("Answer for it at The Tipsy Kettle") is done when the verdict falls.
- **One member answers each time**, and all of them hear everything. The engine
  picks the one the player names, or else the one who has been silent longest.
  The council has heard enough after two statements for each member, so four in
  Mossbrook, and says when one is left. An answer that fails does not count.
- **What each member knows**: each has its own `NpcBrain`, so its own prompt: what
  it saw or was told and by whom, its suspicion, its memory of the player, its
  secrets. The matter is always in "What has been happening", even when it has
  faded; a member the news has not reached has nothing there. All members also
  have the **reports**, as in the decision on the case, because those were made to
  the council as a whole.
- **In a hearing** a member can only talk and `remember`: no gifts, quests or
  lookups. Its `suspicion_delta` and the player's `conduct` count as in any
  conversation, so threatening the council is a threat.
- **The lean**: every reply has one, `acquit`, `mild` or `harsh` (an enum in the
  hearing's own schema). Only leans given after the player's last words count. So
  when the hearing ends, the members who did not give the last answer each give a
  **closing word** with their lean, at the same time, one smart-tier request each.
  If that fails, the member leans as far as it suspects the player: `harsh` from 75,
  `mild` from 50. A hearing always ends in a verdict.
- **The verdict** is the engine's. The leans count 0, ½ and 1, and their average is
  the place on the ladder of the profile's penalties, from the mildest to the
  harshest. `dismiss` is always on it; `summon` and `call_watch` never are, as they
  would not end the matter; `banish` only for a crime of weight 80 or more. When
  everything stolen is back, `restitution` becomes `watch`. For a theft in
  Mossbrook:

  | Leans | Verdict |
  |---|---|
  | acquit, acquit | `dismiss` |
  | acquit, mild | `watch` |
  | mild, mild, or acquit, harsh | `restitution` |
  | mild, harsh | `fine` |
  | harsh, harsh | `trade_ban` |

  It replaces the summons on the same case and applies like any decision. The
  player is told every verdict, also a dismissal or being watched, and the Journal
  says what each member was for.
- **Leaving** (Esc) ends the hearing. The members judge by what was said so far, in
  the background, and a toast or the Journal tells the verdict. Who leaves without
  a word is judged without their word. A save made before the verdict keeps the
  summons, so the player can come again.
- **The village hears of it**: a hearing is an [event](#world-events) (`hearing`,
  weight 25), with the verdict, known first-hand to the members and whoever is in
  earshot. It is light news, so it goes round in plain words and stays in the
  village. It is nobody's deed: it gives no reputation and no suspicion.
- **Measured** (Sonnet, three hearings each; Brannoc all but sure, but he did not
  see it): silence got `mild` from both members and restitution every time; an
  account that Elowen could vouch for, with an offer to open the pack, got `acquit`
  from both and a dismissal every time.

### Ways back

- **There is always a way back, but never by time passing.**
- **Standing under the law** is repaired by transaction: a fine,
  restitution, or **penance**, a quest the authority offers
  (`offer_quest`), checked by the engine. That lifts a ban. A banished
  player asks through the petition route.
- **Feelings do not reset.** A crime or serious conduct leaves a
  **grievance** in the NPC's memory that does not decay. It sets a
  **ceiling on the NPC's attitude**, lower the closer they were to the
  victim. Words cannot lift it: `attitude_delta` moves the attitude only
  below the ceiling. Deeds can: completed quests for the NPC, gifts that
  matter, help the engine can verify, each raises the ceiling a step, so
  repeated help turns them around. A place's reputation works the same,
  lifted by help that serves the community.

**As built** (#123; the law's side in `LawBook`, the NPCs' in `NpcGrievances` and
[their memory](#npc-memory)):

- **Penance** is an `offer_quest` like any other. While a ban is in force, the
  **engine** makes whatever quest the right NPC offers a penance for it
  (`Quest.penance` is the case's id); the model does not have to say so. Under a
  `trade_ban` that is any member of the authority; under a `banish`, only the
  go-between, where they hear pleas. Their prompt says that they can lift it and
  how, everyone else's under a trade ban names whom to ask, and so does the toast.
- **A penance has no reward**, as it lifts the ban instead: one in the proposal is
  ignored. It can be under way beside another quest of the same NPC's, so an old
  quest that can no longer be done does not bar the way back.
- **It can always be done.** Anything it has the player fetch may be replaced by
  its equivalent in the goods fines are paid in ("Bring 3 × Glowcap (or 8 × Oak
  branch) to Marta Hollyhock"), because nobody sells to someone under a ban. For
  the banished, the engine rejects an objective with anyone who sends them away.
- **When it is turned in**, the ban is lifted for the whole village and a toast
  says so. One penance lifts one ban, the gravest first. Another penance for the
  same case is dropped then.
- **Being watched** ends with any quest done for a member. That is an ordinary
  quest, with its reward. The other penalties are orders, whose way back is to do
  what they say; the members' prompts say that too.
- **Paid for** (`WorldEvents.atone`): a case settled by a fine, restitution,
  penance, or at the end of being watched. From then on nobody in that village
  refuses to trade, confronts or reports the player over it
  ([Suspicion](#suspicion)). Dismissal and a summons are not payment.
- **The petition** by letter is allowed in the data, but nothing handles it yet, as
  no village uses it.
- **A grievance** comes from an event of weight 30 or more (so a theft, a real
  threat, extortion, a killing) against the NPC itself, someone it is tied to, or
  someone it knows, when it holds the player to have done it: it saw them, was told
  it was them and suspects them by at least 50, or is all but sure (75). It takes
  shape every game hour and in every turn. If the player then **talks the NPC out of
  its suspicion** (below 50), it goes: that is being believed innocent, not being
  forgiven, and cannot happen to an NPC that saw it.
- **Its ceiling** is 20 less half the event's weight times how much the NPC cares
  ([World events](#world-events)):

  | | The victim | Kin or a friend | Who knows them |
  |---|---|---|---|
  | Threat (30) | -25 | -10 | 5 |
  | Theft (40) | -40 | -20 | 0 |
  | Extortion (50) | -55 | -30 | -5 |
  | Killing (100) | – | -80 | -30 |

- **Deeds**: each raises the ceiling of all that NPC's grievances by **10**, and
  the attitude itself stays the NPC's to change. From **60** (devoted) on a grievance
  is made up for. A deed is a **quest** done for that NPC, but not an order or a
  penance, or a **gift** that matters.
- **Gifts**: the [Conversation](#conversation) has a **Give** button, which hands
  the NPC one thing from the pack. The NPC sees it in its next turn. A gift counts
  as a deed when it is of tier 2 or better and not stolen, once a day for each NPC,
  and once for each kind of thing. Goods stolen from that NPC are simply back with
  it. The banished can give nothing to those who send them away.
- **The village's good opinion**: a quest done for a member of the authority (not a
  penance) is also an event, `help` (weight 20), that goes round as light news. Only
  that is set off against bad deeds in the [reputation](#conduct); kind words are
  not.
- **Measured** (Sonnet, two conversations each): asked how to put it right, Marta
  under a trade ban and Elowen at the forest edge for a banished player each offered
  a penance the engine accepted, within two replies.
- **The numbers** are first guesses, at the top of `NpcGrievances` and `NpcMemory`.

### Order of work

1. #114 Knowledge scopes (the prompt-scaling part): done.
2. #115 Lookups with a stalling line: done; #116 rumours: done.
3. #117 The event log and its spread: done.
4. #118 Conduct and reputation: done; #119 witnesses, evidence and theft: done.
5. #120 Suspicion: done.
6. #121 Law profiles and the authority's decision: done.
7. #122 The council hearing: done; #123 ways back: done.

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
    (position, facing, camera, and the name chosen in the
    [character creator](#player-character)), `appearance` (the player's
    look, `CharacterAppearance.to_dict`: race, slider values, skin, eye and
    hair colours, hairstyle and beard ids), `inventory` (the player's pack: its stacks,
    each a whole item and a count), `equipment` (what the player wears:
    each filled slot, `chest`, `head` or `weapon`, with its whole item,
    colours included; a save without it loads with nothing worn),
    `recipes` (the player's
    [recipe book](#crafting)), `pickups` (the gathered material pickups, by
    node path, and the day each was gathered), `goods` (the
    [owned goods](#items) that were taken, by node path), `npcs` (each NPC's position,
    facing, goal, the place a reached goal holds it at, and its inventory),
    `quests` (the [quests](#quests), offered, active, completed and failed,
    each whole with its objectives' progress and its reward, and the number
    the next quest id takes), `events` (the [event log](#world-events), each
    event with who knows of it, how, since when and whom they tell, what feeds
    their [suspicion](#suspicion) and whether they reported it, whether it
    is held back, in game hours since day 1,
    00:00, the [evidence](#witnesses-and-evidence), who saw the player near
    which place, and the number the next event id takes; a save without it
    loads with none), `law` (the [cases](#the-law), each with its reports, what
    was decided and why, whether it is settled, whether there was a hearing and the
    id of its order, and the
    number the next case id takes; loaded after the events and dropped with an
    error when its event is not there);
  - `npc_memory/<npc id>.json`: one per NPC, its [memory](#npc-memory).

  Every file is pretty-printed (tabs, one key per line) so the owner can read
  and hand-edit it. Floats are written at full precision, so a load gives
  back exactly what was saved.
- **`SaveSystem` autoload** (`scripts/save/save_system.gd`). It does not know
  the game's systems: each one registers a section of `world.json`
  (`register_section(name, save, load)`) or a directory of the slot
  (`register_directory(name, save, load)`). The village registers the clock,
  the player, the player's appearance, the player's inventory, the player's
  equipment, the recipe book, the pickups, the goods, the quests, the events and the law, its
  `NpcSpawner` the NPCs and their memories. A system that
  registers after a save was loaded (the village is built after Continue)
  gets its part at once. A new game starts from nothing, or from what the
  character creator hands `new_game(start)`: the `player` section with the
  name and the `appearance` section, which the village's player gets the
  same way.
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
- **Main menu** (`scenes/ui/main_menu.tscn`, the main scene): the game's
  title in `title-xl` Cinzel (there's no logo yet) over a `BvMenu`:
  Continue (only when there is a save; it loads it), New game (opens the
  [character creator](#player-character); its Confirm starts afresh, and
  the save on disk is overwritten by the next save, while its Back leaves
  the save alone), Settings (the [settings window](#settings), over the
  menu) and Quit. Under
  it a line says when the save was made and how long the game has been
  played, or why Continue can't be chosen. Up and down (keyboard or
  gamepad) move the focus between the items that can be chosen, and the
  focused one is lit. It sits on `surface-0`, or dims a world behind it
  with the scrim (`over_world`).

![Main menu](images/ui_main_menu.jpg)

## Items

Crafting and quests both need items. Every item gets its visuals from a fixed
set of stock models and icons, so the runtime AI can never invent an item the
game cannot draw.

**Data** (`data/items/`, loaded and validated by `WorldData` with the rest of
the [world data](#world-data)):

- `base_types.json`: the **base item types**, a fixed list: blade, spear,
  hammer, staff, gauntlet, goggles, amulet, potion, gadget, tool, trinket, food,
  jerkin, breastplate, cap, headscarf, helmet and great helm.
  Each has a `name`, a `description`, a `usage` hint (`main_hand`, `hands`,
  `head`, `body`, `neck`, `pocket` or `consumable`, listed with their
  meanings under `usages`), the `stats` keys its items may carry (from the
  file's `stats` list: damage, reach, speed, defense, insight, warding,
  luck, efficiency, healing, potency, nourishment), a stock `mesh`, an
  `icon` and a default `tint`. Food was added to the issue's list for the
  tavern's stew and bread.
  - A **worn** base type also has a `slot` (`chest`, `head` or `weapon`)
    and a `gear` piece from `assets/gear/` ([Gear](#gear)) for that slot:
    blade (the sword), hammer, staff (#70), jerkin (the leather jerkin),
    breastplate (the iron breastplate), cap, headscarf (#41), helmet (the
    open helmet) and great helm (the full helm). Its `mesh` is the piece's model, its icon is rendered from
    the piece, and its `tint` is the piece's primary colour.
- `materials.json`: 14 **materials** fitting the lore (oak branch, river reed,
  river clay, flint, dried herbs, copper pipe, iron ingot, brass cog, spider
  silk, glowcap, glowmoss, owl feather, ember shard, spirit amber), each with a
  **tier** (1 to 3; `WorldData.MAX_TIER`), **properties** from the file's
  `properties` list (sturdy, flexible, light, sharp, malleable, conductive,
  mechanical, flammable, fiery, alchemical, luminous, arcane), a description,
  a `mesh`, an `icon` and a `tint`. These are what the crafting
  [power budget](#crafting) weighs.
- `items.json`: **ready-made items**, the NPCs' goods (healing salve, spirit
  charm, horseshoe, glowcap stew, ale, bread) and ready-made gear (a leather
  jerkin, an iron breastplate, a felt cap, an open helmet, a full helm, an
  iron sword and a smith's hammer, and what the NPCs wear (#41): Marta's
  homespun tunic and red headscarf, Elowen's warden's jerkin and
  leaf-carved staff (#70) and Brannoc's smith's jerkin): a base type, a name, a tier, a tint,
  stats (only the base type's keys) and a description. Gear gives
  **`tints`** instead of `tint`: up to three colours, `primary`,
  `secondary` and `trim` (the primary is required).

Validation reports unknown usages, stats, properties and base types, tiers
out of range, colours that are not `#rrggbb`, missing meshes, icons and icon
masks, and ids used twice: materials and items share one id space, which is
also what an NPC sheet's `inventory` names. It also reports a worn base type
with a `slot` but no `gear` (or the other way round), an unknown slot or
gear piece, a piece for another slot, an item with both or neither of `tint`
and `tints`, `tints` with an unknown channel or no primary, and `tints` on
an item that is not worn.

**Instances** (`Item`, `scripts/items/item.gd`): a material or an item of a
base type: `id`, `kind` (`material` or `item`), name, base type, tier, tint,
stats, properties and description. A gear item also has `tints`, its
secondary and trim colours; its `tint` is the primary (`gear_tints()` gives
all three). An item with a single tint keeps working: the tint is its
primary colour, and the gear piece's own colours fill the channels it leaves
out. An instance holds all of it and is saved whole (`to_dict`/`from_dict`:
a gear item's colours as `"tints": {"primary", "secondary", "trim"}` beside
its `"tint"`; a channel that is not a colour is dropped on load), so an item
crafted at run time needs no entry in the data files. Items with the same id
are the same kind of thing.

**Owner** (`Item.owner`, #119): an NPC's id while somebody else holds what is
that NPC's, else empty: the item belongs to whoever holds it. Only theft sets it
([Witnesses and evidence](#witnesses-and-evidence)). A stolen item keeps its
owner in the pack, when worn, in another NPC's hands and through a save, and its
item card says "Belongs to Brannoc Ironvein". Back in its owner's hands it is
simply theirs. What an NPC gives away is the player's. Something crafted from
stolen materials is the player's own.

**Rarity** (`ItemRarity`, `scripts/items/item_rarity.gd`): items have a
tier, and the UI shows a rarity (slot edges, item name colours, the
tooltip's type line). This is the one place that maps them: tier 1 is
common, 2 uncommon, 3 rare, and an unknown tier is common. Epic and
legendary are in the design system but no tier maps to them yet.

**Inventory** (`Inventory`, `scripts/items/inventory.gd`): a list of stacks.
Items with the same id and owner stack, up to 99 to a slot, so stolen goods stay
apart from the player's own; what a craft or a quest takes is the player's own
first. The player's pack has 24
slots (`Player.inventory_slots`), an NPC's stores have no cap. Adding and
removing are all or nothing, so a full pack never takes half a gift. The
village saves the pack as the `inventory` section of `world.json`.

**Equipment** (`Equipment`, `scripts/items/equipment.gd`; the player's
`equipment`): three slots, chest, head and weapon, each holding one item of
a worn base type. Equipping takes one of the item out of the pack and puts
it in its base type's slot; unequipping puts it back. Both are all or
nothing:

- equipping into a filled slot swaps the two items, and is refused when the
  pack has no room for the one taken off (taking the last of a stack frees
  its slot, so a full pack can still swap);
- unequipping into a full pack is refused;
- a refusal comes back as the reason ("Your pack is full: make room to take
  off the Leather jerkin."), which the player sees in a "Pack full" toast;
- an item that is not gear cannot be equipped ("Bread cannot be worn.").

`Player.equip` and `Player.unequip` do this, and the model **shows what is
worn at once**: each slot's gear piece through `CharacterGear`, in the
item's colours, hiding the body zones it covers, and the hair, ears and face
as the piece says. A new look (`set_appearance`) keeps the gear on. The
village saves the equipment as the `equipment` section of `world.json`.

**Inventory screen** (`scenes/ui/inventory_screen.tscn`, `InventoryScreen`): a
[`BvWindow`](#ui) titled "Inventory". I opens and closes it, and Esc and the
close knob close it too; it does not open while something else has the
player's controls (a conversation, the recipe book), so only one of the two
is open at a time. On the left, under a "Worn" heading, the three worn
slots (large `BvSlot`s named Chest, Head and Weapon under them); on the
right, under "Pack", a `BvGrid` of the pack's 24 `BvSlot`s, 6 by 4, empty
ones included as the empty variant, each with the item's tinted icon, its
count and its rarity's edge. A `BvTooltip`, on hover and at once on focus,
gives the name in its rarity's colour, the type line (the base type, or
"Material", and the rarity in words), the stats with their signs, the tier
and a material's properties (or, for gear, how it is worn: "Worn on the
body", "Worn on the head", "Held in the hand") in `body-sm`, and the
description in quotes. The arrow keys and the d-pad move the selection (the
focused slot, with the brass outline) through the slots, and the tooltip
follows it. The footer counts the used slots ("17 / 24") and has one
action: **Equip** for a selected pack item that can be worn, **Unequip**
for a selected worn slot that holds something, disabled otherwise.
Double-clicking a slot does the same. There is no drop yet. The player's
controls are taken while it is open.

![The inventory: the jerkin, helmet and sword in the worn slots](images/equipment_inventory.jpg)

**Gathering**: 20 `MaterialPickup`s (`scenes/items/material_pickup.tscn`, an
[interactable](#camera-and-controls)) under each area's `Pickups` node, placed
by x and z and put on the ground by the terrain (`snap_to_ground`), with no
collider, so the navigation mesh is not changed. They show the material's
model, turning slowly, and offer "Gather" and the material's name; using one
adds it (one, or two or three of the common ones) to the pack, with an "Item
acquired" toast, and it disappears, or a "Pack full" toast says to make room
and it stays. A gathered pickup **grows back at the start
of the next in-game day** (`GameClock.day_changed`); which ones are gathered,
and on what day, is the `pickups` section of `world.json`. Where they lie is
in [`WORLD.md`](WORLD.md#materials-and-goods): glowcaps in the ring of
standing stones, reeds and clay on the riverbank, flint at the rockslide, an
ember shard behind the survey stakes, and so on.

**Owned goods** (`OwnedGoods`, `scenes/items/owned_goods.tscn`, #119): things in
the world that belong to an NPC. They offer "Take", with the name and whose it
is ("Iron sword (Brannoc Ironvein's)"); taking them puts them in the pack, still
the owner's, and is a [theft](#witnesses-and-evidence). In Mossbrook there are
six, on a goods rack (`assets/mossbrook_props/goods_rack.glb`): Brannoc's by the
smithy (a sword, horseshoes, ingots) and Marta's by the tavern (bread, ale,
stew). What is taken stays gone; nothing is restocked. They are not what the NPC
carries, and it cannot give them.

**NPC inventories**: each `Npc` carries an `Inventory` filled from its
sheet's `inventory`, saved with the NPC (the `npcs` section), and shown in its
prompt as it is now. `give_item` is the second real NPC action (after
`walk_to`): it is checked against what the NPC carries and the room in the
pack, and moves the items (see [NPC turn protocol](#npc-turn-protocol)).

**Visuals** (`ItemVisuals`, `scripts/items/item_visuals.gd`): a material is
drawn with its own model and icon, an item with its base type's. The models
are in `assets/mossbrook_items/` (CC0), generated by
[`tools/generate_props.gd`](../tools/generate_props.gd), except the tool,
which is the Kenney Survival Kit's pickaxe, and the worn base types, which
are their gear pieces (below). Each generated model has
one surface in white with a material named `tint`, which the item's tint
replaces at run time; a model without one (the Kenney one) is multiplied by
the tint all over. The icons (`assets/mossbrook_items/icons/`, 128 px) are
rendered from the models by
[`tools/render_item_icons.gd`](../tools/render_item_icons.gd) in an offscreen
viewport (it needs a renderer: `xvfb-run -a godot --path . -s
tools/render_item_icons.gd -- --only <icon name>`), each with a tint mask (`<icon>_mask.png`, white
where the tint goes); `scenes/items/item_icon.gdshader` multiplies the tint
in. The tool renders each icon in a Godot process of its own, so an icon
depends only on its own model: adding a base type or material rewrites only
its own icon, not the others' (#66). That byte-identical output is a
convenience while iterating on one icon, not a requirement: an approved icon
is not re-rendered unless its model changes (see
[Asset lifecycle](#asset-lifecycle)). So a tinted crafted item shows its
tint both in the world and in its icon, from one model and one icon per base
type.

A **gear** item is drawn as its gear piece, in its three colours. Its icon
(`assets/gear/icons/<piece>.png`) is rendered by the same tool from the
piece with its tints white, and its mask is the piece's own tint mask
rendered unshaded: R, G and B where the primary, secondary and trim go. The
icon shader then multiplies each channel by its own colour
(`three_channels`); a one-channel icon is tinted as before.

![Glowcaps in the ring of standing stones](images/items_pickup.jpg)
![The inventory: crafted goggles with their tooltip](images/items_inventory.jpg)
![Elowen gives the player a healing salve](images/items_give.jpg)

## Crafting

Crafting is **AI-judged**: the player describes what they try to make from the
materials they have; the runtime AI judges whether it works and what comes
out, and the engine holds the result to the game's rules
([AI proposes, engine disposes](#ai-proposes-engine-disposes)).

**At the bench**: using the village's crafting bench opens the crafting panel
(`CraftingPanel`, `scenes/ui/crafting_panel.tscn`), a `BvWindow` titled
"Workbench". On the left a `BvGrid` of the [materials](#items) in the pack as
`BvSlot`s (count, rarity edge and item card on hover or focus). Choosing a
slot moves one of that material into the row of **chosen-material wells** on
the right (at least four, clear when empty), where small iron − and +
buttons set the count, up to what the pack holds; the grid's slot shows what
is left, and is empty when all of it is in a well. Under the wells, the power
budget of the choice. Then the intent: a labelled text area ("What are you
trying to make?", with an example as placeholder, never as the label; Enter
crafts, Shift+Enter is a new line). The footer has the brass **Craft** with
a ghost **Clear** left of it; Craft is disabled, with the reason in the
footer, while nothing is chosen or the intent is empty. While the AI judges,
"The bench whirs and clanks…" shows with a gear glyph and the `BvThinking`
dots (still with reduced motion), the inputs are disabled, and the game
never waits on it. The result, under the intent: on success the item in a
large slot beside its item card (a `BvTooltip`: name in its rarity's colour,
type line with the rarity, signed stats, its description in quotes), with
the AI's flavour text, "Its power was tempered by the materials." when the
engine clamped it to the budget (see the guardrails below), and what it used; on a failure
the flavour text and "Your materials are untouched.". While the panel is
open the player's controls are taken, the mouse is freed and the game clock
is paused, as in a [conversation](#conversation); Esc and the close knob
leave. A craft still running when the panel closes still finishes: the item
made gets its "Item acquired" toast (as every craft does), and a failure a
"Nothing made" toast.

**Judgement** (`Crafter`, `scripts/crafting/crafter.gd`): one request on the
tier in `rpg/crafting/tier` (`smart` by default; `fast` works too), with its
own prompt, separate from the NPCs': the system prompt gives the lore, the
base item types (with their usage and allowed stats) and the stats' meanings,
and how to judge; the user message gives the chosen materials (tier,
properties, count, description), the power budget and the intent. Prompt and
message together stay under 12,000 characters (about 3,000 tokens) with
every material chosen and the longest intent (`Crafter.CHAR_BUDGET`; a test
holds the authored data to it). Each base type adds about 130 characters
to the system prompt, and each material about 170 to that worst case. **The
budget was 9,000 until #76**: the `staff` base type (#70) took the prompt
to 9,003, and the staff's description had to be cut to fit. The prompt
then stood at about 9,000 (6,240 system prompt, 2,770 user message with
all 14 materials), and a craft of two materials at about 7,000. The budget
was raised, rather than the lists made more compact or filtered: the
prompt is still a small fraction of what the model reads well, a judgement
takes about 4 s and most of that is writing the reply, so 3,000 more
characters cost little time or money; compacting would have won a few
hundred characters once; and the base types should not be filtered, because
the AI chooses among all of them (the materials already are: only the
chosen ones are listed). The 3,000 characters of headroom hold about 20
more base types or materials. When the world outgrows that, the next step
is to make the base-type list more compact (it repeats each usage's text
on every line) before raising the budget again. The reply schema:

```json
{
  "success": "bool",
  "flavour_text": "string",
  "item": { // or null
    "base_type": "string", "name": "string", "description": "string",
    "tint": "#rrggbb",
    "tints": { "primary": "#rrggbb", "secondary": "#rrggbb", "trim": "#rrggbb" },
    "tier": "number (optional)",
    "stats": { "<stat>": "number" },
    "consumed": [ { "material_id": "string", "count": "number" } ]
  }
}
```

`item` is required, and `null` on a failure. It used to be optional, and the
smart tier then left it out of 9 of 20 crafts it judged a success, which the
engine has to refuse (#190). Since it must be written, 15 of 15 successes had
a real item (12 of them for the request that failed 9 of 20 times), and 5 of 5
impossible crafts were still judged a failure, with `null`. A success with
`null` is refused like before, and not asked again: it was never seen, and the
materials are kept.

`tints` is left out when the item is not gear: the
system prompt marks the worn base types "Gear." and asks for their three
colours, following any the player names. Measured on the smart tier
(Sonnet): about 4 s a judgement.

**Power budget** (`CraftingRules`, `scripts/crafting/crafting_rules.gd`):
each unit of a material is worth points by its tier, **4** for tier 1, **10**
for tier 2 and **25** for tier 3; the budget is their sum, **capped at 20, 50
or 120** by the highest tier among them. So a flint and two oak branches give
12, a brass cog and a glowmoss 20, three iron ingots, two brass cogs and a
glowmoss 60 capped at 50, an ember shard and two iron ingots 45. The budget
is that of what the item **consumes**, not of everything chosen. An item's
stats may add up to the budget, and its tier may be at most the highest tier
consumed (by default it is that tier). The prompt states the budget; the
engine enforces it.

**Guardrails** (what the engine does with the AI's proposal):

- A `base_type` that is not one of the [base types](#items), or a success
  with no item: the attempt is **refused**, as a failure ("The bench whirs,
  clanks and falls silent…"), and nothing is consumed.
- Stat keys the base type does not allow, and values that are not positive
  numbers, are dropped. Stats are rounded to whole numbers; a total **over
  the budget is clamped**, not refused: every stat is scaled down in
  proportion (rounded down), and one that comes to 0 is dropped. A tier above
  the highest consumed is capped. The flavour text is kept.
- `consumed` must be a subset of the chosen materials, in whole counts;
  otherwise **everything chosen is consumed**.
- The name is cut to 40 characters (blank: the base type's name), the
  description to 240, the flavour text to 400; a tint that is not `#rrggbb`
  becomes the base type's.
- For gear (a worn base type), each of `tints`' channels that is missing or
  not `#rrggbb` takes a consumed material's tint instead: the primary the
  item's `tint` if that was good, else the first material's; the secondary
  the second material's (or the first's); the trim the third's (or the
  last's). A colour is never applied raw. `tints` on an item that is not
  worn are dropped.
- What the engine changed is logged to the debug console.

**Failure rule**: on `success: false` the flavour text is shown and **the
materials are kept**. This is deliberately forgiving for now, so that
experimenting costs nothing but time; a provider error or an unusable reply
also keeps them, and says to try again. A craft that would not fit in a full
pack is undone, materials back in place.

**What comes out**: a new `Item` of the base type, with the AI's name,
description, tint (for gear, its three colours) and (clamped) stats, so it
is drawn with the base type's model and icon in its own tint; gear can be
[worn](#items) at once. Its id is `crafted_` and the name in snake
case (`crafted_owlwatch_charm`); two different inventions with the same name
get `_2`, `_3`…, so they never stack together. Items are saved whole, so a
crafted item needs no entry in the data files.

**Canonization: the recipe book** (`RecipeBook`,
`scripts/crafting/recipe_book.gd`). A successful craft records a recipe: the
materials chosen, the materials consumed, the item made (whole) and the
intent. Recipes are found by their **key, the sorted multiset of the chosen
material ids** (`brass_cog,glowmoss,glowmoss`); one key can hold more than
one recipe (the same materials, another intent). When the chosen materials
match a known recipe, a `BvList` row "Make <name>" (the item's slot, its name
in its rarity's colour) above the intent crafts it at once **with no AI
call** (it uses the recipe's consumed materials); Craft still asks the AI, to
try another intent. The
recipe book screen (`RecipeBookScreen`, `scenes/ui/recipe_book_screen.tscn`)
is a `BvWindow` titled "Recipe Book": on the left a `BvList` of every recipe
(a slot with the item's icon, its name in its rarity's colour, its base type
and materials), on the right the selected recipe's item card (a `BvTooltip`)
and the materials it uses, each with how many the pack holds. Up and down
move the selection. B opens it anywhere, read only, and B, Esc and the close
knob close it; the Workbench's Recipe book button opens it at the bench, where
the footer's Make button makes the selected recipe (enabled when the pack
holds its materials, else the footer says what is missing). The book is the player's, saved per save slot as the `recipes`
section of `world.json`.

**Not yet**: crafting quality depending on player skill (see
[`PROGRESSION.md`](PROGRESSION.md#crafting)) or the kind of bench;
crafted items as inputs to other crafts; more than one item from one craft.

![The Workbench while the AI judges: the bench whirs and clanks](images/crafting_working.jpg)
![Crafting a charm at the Workbench: the AI's judgement, with the item's card](images/crafting_result.jpg)
![The recipe book, a recipe selected: its card and its materials](images/crafting_recipe_book.jpg)
![The crafted charm and spear in the pack, each in its own tint](images/crafting_inventory.jpg)
![A jerkin crafted in the colours asked for: forge-red, laced in black, edged in gold](images/equipment_crafted.jpg)

## Quests

Quests come out of conversation, not a dialogue tree: an NPC proposes one
with the `offer_quest` action, and the engine checks it and owns its state
from then on ([AI proposes, engine disposes](#ai-proposes-engine-disposes)).
Hand-scripted quests were rejected.

**Model** (`Quest`, `scripts/quests/quest.gd`): an id (`<giver>_<n>`, e.g.
`marta_1`), the giver (an NPC id), a title, a description, a state
(`offered`, `active`, `completed` or `failed`), 1 to 3 objectives and a
reward. Objective types:

| Type      | Params                                      | Done when |
|-----------|---------------------------------------------|-----------|
| `fetch`   | `item_id` (a material or item), `count` (1–10), `npc_id` (default: the giver) | the player talks to that NPC carrying them: they are handed over. Its progress is how many the pack holds. |
| `deliver` | `item_id` (an item the giver owns), `count`, `npc_id` (another NPC) | the giver hands it over on accepting; done when the player talks to that NPC carrying it |
| `visit`   | `place_id`                                  | the player comes within 6 m of the place's marker |
| `talk`    | `npc_id` (another NPC), `topic`             | that NPC, in a conversation, proposes a validated `complete_objective` |

There is no combat objective: fighting is rare and undesigned (an
[open question](#open-questions)).

**Offering** (`QuestLog`, `scripts/quests/quest_log.gd`, one per village):
`offer_quest` carries `title`, `description`, `objectives` and `reward`. The
reward is items from the NPC's inventory (`{"item_id", "count"}`, up to 10),
or an item it makes for the player (`{"crafted": {base_type, name,
description, tint, stats}}`), held to a small power budget of **20** (a tier-1
craft's cap) and tier 1 by the crafting rules (`CraftingRules.item_within_budget`;
see [Crafting](#crafting)); its id is `quest_<quest id>`. The engine checks
the proposal: every target must exist (item and material ids, NPC ids, place
ids; a name such as "Glowcap", "Elowen" or "the forest edge" is accepted for
its id, but only a whole one: a `glowcap_soup` is not taken for a glowcap), fetch counts are 1 to 10, a deliver must be something the giver owns
and go to another NPC, a talk must be with another NPC, and the giver must own
the reward and what it hands over. An invalid proposal is rejected with the
reason ("objective 1: unknown item "dragon_egg"") and dropped; the NPC's
line still plays. Each NPC has at most one quest under way: while the
player is on one of its quests, it cannot offer another, and a new offer
replaces one the player has not answered. The quest giver's prompt carries
its quest seed (see [World data](#world-data)); any NPC may offer quests, held
to the same checks.

**Accepting**: the offer shows as a quest card in the
[conversation](#conversation), with Accept and Decline. Agreeing in words
counts too: the NPC's next turn may propose `accept_quest`, checked against
its waiting offer. On accepting, the reward items are taken from the giver
and **held by the quest** (so the giver cannot give them away meanwhile), and
anything to deliver goes into the pack. Declining forgets the offer, and the
NPC's next turn sees "(I decline your quest …)".

**Progress** comes from game events: the pack changing (a fetch's progress),
talking to an NPC (what is to be brought to it changes hands, with a line in
the transcript), coming near a place (the village checks four times a
second), and validated `complete_objective` actions. The HUD toasts a quest
being accepted, each objective done ("Quest updated") and the quest being
turned in.

**Turning in** happens by talking to the giver. Its prompt shows the quest
with each objective's progress and says when every objective is done, and
`complete_quest` is rejected until they all are, and when the pack has no
room for the reward. When it is accepted, the reward goes into the pack
(exactly once: the quest is then `completed`), and the giver keeps a core
fact in its [memory](#npc-memory) ("Did the task I set them, "<title>", and
got their reward"), through `remember`'s checks. Nothing fails a quest yet;
`QuestLog.fail` gives a held reward back to the giver for when something
does.

**Orders** (#121): whoever keeps [the law](#the-law) can put an order on the
player (`QuestLog.impose`; `Quest.ordered_by` says who). It is active at once,
cannot be declined, has no reward, does not count as its giver's quest, and is
completed as soon as its objectives are done. Its fetch may take something else
instead ("Bring Iron sword (or 8 × Oak branch) to Brannoc Ironvein"). The HUD says
"By order of the village council" and "Order fulfilled", and the Journal names the
authority where a quest names its giver. A summons has an objective only an order
can have, `hearing` (`place_id`), done when [the hearing](#the-council-hearing) is
over.

**Penance** (#123): while a ban is in force, what those who can lift it offer is a
penance (`Quest.penance`): accepted, done and turned in as any quest, but without a
reward. The quest card says "Penance, offered by …", and the Journal "No reward:
this is a penance". See [Ways back](#ways-back).

**Quest log** (`QuestLogScreen`, `scenes/ui/quest_log_screen.tscn`): J opens
and closes it (Esc and the close knob close it too; it does not open during
a conversation). It is a `BvWindow` titled "Journal" with two `BvTabs`:
"Active" (with its count) and "Completed" (completed and failed quests). It
opens on Active, or on Completed when nothing is under way but something is
done. Each tab is a `BvList` of quests: the title, the giver and their
village in italics ("Marta Hollyhock · Mossbrook") and the objectives done
("1/2"). Beside it a `BvParchment` shows the selected quest: the title,
"Given by <NPC>", the description (no drop cap: those are for letters and
books), the objectives (a done one is struck through in wax red and crossed
in its box; a fetch under way says "2/3 in your pack") and the reward line
("(received)" once turned in). There are no buttons on the parchment. Up
and down move the selection; left and right (keys or d-pad) and the shoulder
buttons switch tabs. An empty tab says so in words ("No quests yet. Talk to
the villagers — someone may need a hand."). Quests are saved as the `quests`
section of `world.json` (see [Save files](#save-files)).

![Marta offers a quest of her own making: the quest card](images/quests_card.jpg)
![The Journal, part way through: the forest edge visited and struck through, the glowcaps still to find](images/quests_log.jpg)

## Player character

- A **blank slate**, created by the player.
- **Races**: the first playable races are **human, elf and dwarf**. Human is
  the base body as it is; an elf is taller and slimmer, with pointed ears; a
  dwarf is short and broad, with short legs, and is the stress test for
  everything that has to fit any body. Further races, among them a gnome and a
  clockwork/automaton race as the steampunk entry point, are an
  [open question](#open-questions).
- NPCs may react differently to the player's race. This emerges from the runtime
  prompts; it is not scripted. The NPC's system prompt (#55) has a short
  section, "The player, as you see them", built by
  `NpcPromptBuilder.player_text` from the player's appearance and name:
  - **Race**: "They are an elf." (the race's name from `races.json`).
  - **Build**, only when it is unusual for the race: a height or weight slider
    at least halfway from the race's preset to the end of the race's range
    (`VISIBLE_TRAITS`, `VISIBLE_TRAIT_SHARE`) reads "unusually tall",
    "short", "heavyset" or "slender" *for that race* ("They are a dwarf,
    unusually tall for a dwarf.", though shorter than most humans). The face
    sliders, colours and worn gear are not described yet.
  - **Name**: given only once the NPC has learnt it, that is, when its
    [memory](#npc-memory) holds the name as a whole word (in any case) in a
    fact, the summary or a remembered line ("You have learnt their name:
    Tamsin."); until then the prompt says "You do not know their name, unless
    they tell you." A name told in the current conversation is in the user
    message at once and in the system prompt from the next turn. The name is
    cut at 32 characters, the creator's limit. A name that is also a common
    word ("Hope") counts as learnt once the word is remembered: a slip
    towards an NPC that knows the name, accepted for a simple rule.

  No look (the plain base body) and no name leave the section out.

Decided on 2026-12-12. The base body is built and is the player's model
(#35, a look test the owner judges), its body and face sliders and the
baked appearance are built (#36), and so are the races (#37), the eye
colour (#46), the character creator (#38) and gear fitting (#39).
The player is the base body baked to the look made in the creator, and so
are the NPCs of the playable races, each to the look its sheet gives (#41);
an NPC of another race (Fizzwick, a gnome) is still a KayKit character (see
[Art direction](#art-direction)).

- **One parametric base body** for every humanoid: an MPFB (MakeHuman's
  Blender add-on) human, whose core assets are CC0, in underwear, on **one
  game rig** with one animation set. Built (#35) by
  [`tools/blender/build_base_body.py`](../tools/blender/build_base_body.py)
  with the headless Blender and MPFB toolchain (#34; see
  [Tech choices](#tech-choices)) into `assets/characters/base_body/`, and
  used through `scenes/characters/base_body.tscn`:
  - **Neutral**: MPFB's default macros (gender, age, weight, muscle and race
    mix all in the middle), with height at 0.6, so it stands about 1.80 m.
  - **Lightly stylised proportions**, as MPFB targets baked into the mesh: a
    slightly larger head (the head-scale targets at 0.3–0.35) and hands
    (hand-scale at 0.35), slightly larger eyes and feet, and a smaller,
    simpler nose and mouth. The weights are in the script's `STYLE_TARGETS`.
  - **Parts**: the body, low-poly eyes, eyebrows (eyebrow001) and eyelashes
    (eyelashes01) from the CC0 MakeHuman system assets, and simple underwear
    (a band top and shorts) cut from the body's own faces by the script, so
    it carries the body's UVs and weights. Hair and beards are separate
    pieces ([Hair and beards](#hair-and-beards)). The look is in
    [Art direction](#art-direction).
  - **Rig**: MPFB's game-engine rig (53 bones), exported at 1 unit = 1 m
    facing +Z. Every part (body, underwear, eyes, eyebrows, eyelashes)
    carries the slider blend shapes below.
- **Body and face sliders** are blend shapes on that body (#36), defined as
  data in [`data/characters/sliders.json`](../data/characters/sliders.json)
  (id, group, label, the blend shapes or bone it drives, min, max and
  default), which `CharacterSliders` loads and validates (`WorldData`
  reports its problems at startup):
  - **Body** (15, plus head size): height, weight, muscle, feminine to
    masculine, chest, shoulder width, waist, hips, torso length, leg length,
    arm length, hand size, foot size, neck thickness and neck length.
  - **Face** (30), in sub-groups: brows (height, angle, ridge), eyes (size,
    spacing, height, tilt), nose (length, width, bridge, tip angle, nostrils,
    depth), cheeks (cheekbones, fullness), jaw (width, angle), chin (length,
    width, cleft, projection), mouth (width, height, corners, upper lip,
    lower lip) and ears (size, angle, rotation, lobes). There is no eye-depth
    slider: no MPFB target moves the eyeball, and pushing the lids alone
    would push them through it.
  - **Two-sided**: every shape slider runs from −1 to 1 and has two blend
    shapes, `<id>_neg` and `<id>_pos`, the shapes at its two ends (MakeHuman's
    "decr" and "incr" targets, which are not mirror images of each other); a
    negative value drives the first, a positive value the second. Each end
    is MPFB macro values (height, weight, muscle and gender run to MPFB's 0
    and 1) or MPFB targets with weights, listed in the build script's
    `BODY_SLIDERS` and `FACE_SLIDERS`. The exceptions are the race extras
    (below): one-shape sliders, 0..1, whose one blend shape is named after
    the slider.
  - **The joints move with the shapes**: the build script refits the rig to
    each shape and writes how far it moves each joint to
    `assets/characters/base_body/blend_shapes.json`. `CharacterAppearance`
    moves the skeleton's rests (and redoes the bind poses) to match, so
    knees and elbows bend where the shaped body has them, and scales the
    skeleton's motion scale with the hips' height above the `Root` bone
    (the clips' hips track is in `Root`'s space, and some shapes, the
    dwarf's among them, move `Root` up; #156). Every shape keeps the
    soles where they were, so any body stands and walks on the ground.
    The feet keep about their size while the legs scale, though, so on
    legs shorter than the base body's the trailing ankle is lower at the
    walk's toe-off, and the clip's downward-pointing toes went into the
    ground (2.5 cm on the dwarf). A `ToeGround` modifier on the skeleton
    (`scripts/characters/toe_ground.gd`, #159; on every body since #155,
    as bigger feet's toes go in too) turns each foot's toes up at the
    ball, every frame, just
    enough to keep them out of the ground. Bigger feet also reach further
    from the ankle to the ball, and the clips roll the foot over the ball
    with the heel up at the same pitch on any foot, so the ball of a big
    foot (the foot size slider at 1) went 2.4 cm into the ground in the
    walk and 3.6 cm in the jog as the heel rose. Before the toes,
    `ToeGround` turns each foot up at the ankle just enough to keep the
    underside ahead of the ankle out of the ground (#164), short of
    putting the heel in. Smaller feet are the mirror case: their ball
    stayed off the ground as the heel rose, 1.4 cm above it in the jog
    (the foot size slider at -1). So where a foot's underside ahead of
    the ankle, toes included, reaches less far down than the base body's
    would from the same ankle in the same pose (less what the foot's
    ankle stands lower at rest), `ToeGround` turns it down at the ankle
    by the difference (#168): fully where the base body's foot would be
    within 1 cm of the ground, not at all from 4 cm up, so a swinging
    foot keeps the clip's pitch; never below the floor, and at most 12°
    (all of it would take 18° in the jog and more at the walk's toe-off,
    which looks too pointed). Small feet then touch the ground with the
    toes, about level with it, in the jog. The underside is the shaped
    body's: the points furthest out in directions from ahead to down,
    and the ball's underside, which bends with the toes as the skin
    bends it; the base body's comes from the unshaped mesh. It turns
    no bone but the feet and the toes, so the stride, the ground speed
    and the planted feet stay the clip's.
    Neither a build-time edit of the shared clip nor a scale could do it:
    the bodies are shaped at play time, and at toe-off the leading foot
    is already on the ground, so raising the hips would lift it off.
  - **Face sliders never change the cranium**: a face shape that moves the
    top of the head (within 3.5 cm of the crown) or the back of it (more
    than 5 cm behind the head joint) by more than 2 mm fails the build. So
    "face fullness" (MPFB's head-fat, which moves the back of the head) is
    left out, and the ear-size targets run at 0.7. **Head size is a bone
    scale** (the `Head` bone, 0.85–1.2). That is not the only thing that
    changes the cranium, though: the height macro grows the whole head by
    up to about 21% and shrinks it by up to 16%, and masculinity changes it
    by about 4%. So the build script also fits each shape's change to the
    cranium as a uniform scale about the head joint plus an offset, and
    writes it to `blend_shapes.json` as the shape's `head` entry. A helmet
    follows the bone scale and the sum of those fits (see [Gear](#gear)).
  - **Body zones**: the build script tags every body and underwear vertex
    with a zone in its vertex colour's alpha, as `(index + 0.5) / 16`. The
    zones are head, face, ears, neck, torso, hips, shoulders, upper arms,
    forearms, hands, thighs, shins and feet. The eyes, brows and lashes have
    no zone (alpha 1). A vertex takes the zone of its strongest bone, with
    some exceptions:
    - The head's vertices split into ears (MPFB's ear group), face (in front
      of the ears and below the brows' top + 2 cm) and head.
    - The hips (root and pelvis) stay apart from the torso, so a chest piece
      that stops at the hip hides only the torso.
    - The upper arm's first 36% from the shoulder is "shoulders", so a short
      sleeve hides it.

    The zone names, in index order, are written to
    `assets/characters/base_body/zones.json`. The painterly shader cuts
    away the zones in its `hidden_zones` instance parameter (a bit mask).
  - **No guard rails**: any value within a slider's range is allowed, and
    nothing nudges it towards a "nice" one.
- **`CharacterAppearance`**
  ([`scripts/characters/character_appearance.gd`](../scripts/characters/character_appearance.gd))
  holds one character's look: a race, the slider values (checked against
  the race's ranges), a skin colour (a multiplier on the skin texture, set per instance
  through the painterly shader's `instance_tint`), an eye colour (set per
  instance on the eyes, through the eye shader's `eye_color`, which colours
  only the irises: #46), a hairstyle and a beard (ids of
  [Hair and beards](#hair-and-beards), `""` for none; a save without them
  has none) and a hair colour, the hairstyle's and the beard's (#38, #43; a
  save without it gets the default). The
  colours are per-instance shader parameters, so they cost no material of
  their own and survive `bake`. `set_color` keeps a colour at the 8 bits a
  channel a save holds, so a saved look comes back exactly.
  `randomize_sliders(rng, group)` and `reset_sliders(group)` (to the race's
  preset) work on one slider group (a face group such as `face/nose`, or
  `face` for all of them) or on every slider; `randomize_colors` and
  `reset_colors` on the colours; `randomize_hair` (any hairstyle, and a
  beard half the time, for every race) and `reset_hair` (none) on the
  hairstyle and the beard.
  `to_dict`/`from_dict` refuse an unknown race or slider, an out-of-range
  value, a malformed colour or an unknown hairstyle or beard with a reason,
  as the game data does.
  `apply(model)` shapes a base-body instance live, and puts on its
  hairstyle and beard (`CharacterHair`); `bake(model)` bakes it.
  The debug scene `scenes/debug/character_sliders.tscn` has the model,
  plain generated sliders, a race picker (which shows only the race's
  sliders, within its ranges), Random and Reset (to the race's preset), and
  a walk toggle; it is a test bench, not the creator.
- **Races are a preset, slider ranges and race extras** on the same body
  (#37), not models of their own: every race shares the one mesh, the one
  rig, the one set of animations and the one set of gear.
  [`data/characters/races.json`](../data/characters/races.json) gives each
  race an id, a name, a `preset` (slider values; a slider left out is at its
  default), `ranges` (`[min, max]` per slider, where the race's range is
  narrower than the slider's own) and `extras` (its race-only sliders).
  `CharacterRaces` loads and validates it against the sliders, and
  `WorldData` reports its problems at startup: every range must lie within
  the slider's own, every preset value within the race's range, and no race
  may set another race's extra.
  - **Human**: the base body as it is: an empty preset and the full ranges.
  - **Elf**: taller (about 1.96 m) and slimmer, with higher cheekbones and
    a narrower jaw, chin and nose; its ranges cut off the heavy end of
    weight, muscle, shoulders, neck, brow ridge, nose width, cheeks, jaw
    and chin width, and the short end of height and chin length, so an elf
    face runs longer and finer. Its extras are the **elf ears**: length,
    point and tip angle (`elf_ear_length`, `elf_ear_point`,
    `elf_ear_angle`).
  - **Dwarf**: short (the preset stands about 1.37 m; the height slider
    stops at −0.5 and leg length at 0, so the tallest dwarf is about
    1.52 m), broad-shouldered, heavy, with short legs and arms, big hands, a
    thick, short neck and a larger head. Its extras are a **dwarven build**
    (`dwarf_build`, 0.3–1 for a dwarf: a broad, deep trunk, thick arms and
    legs, broader hands and feet, a thicker neck and shorter legs, beyond
    the shared sliders) and a **heavy brow** (`dwarf_brow`).
    - **Arms as long for its legs as a human's** (#49): in the idle pose a
      dwarf's hand hangs over the upper thigh, its knuckles at the same
      share of its hip height as a human's (about 0.85 to 0.88 against
      0.88; since #155 left the pelvis as modelled, which stands every
      torso about 0.9 cm shorter over the hips, 0.81 to 0.86 against
      0.87), for the shortest and the tallest dwarf the ranges allow as
      well as the preset. (Measured at the fingertips until #109: the first
      idle's fists held them by the knuckles. The relaxed idle's hands hang
      open, and the dwarf's bigger hands carry its fingertips further down
      its shorter legs: the shortest dwarf's reach its knee.) MPFB's height macro already shortens the arms with the body
      (a little less than the legs), so arm length needs no extra link to
      height. What made the arms too long was the dwarven build: MPFB's
      arm `scale-horiz` targets scale along the arm, not across it, and
      lengthened it by about a quarter, so the build now thickens the
      arms with `scale-vert` and `scale-depth` instead.
    - **The knee bend is decided**: in the idle stance a dwarf's knees bend
      a few degrees more than a human's (#37): about 150° against 156° in
      the first idle; in the relaxed one (#109), the standing knee about
      165° against 171° and the free one 152° against 158°. The owner
      reviewed it and approved it (#49); it is part of the dwarf's look, not
      a fault to fix.
  - **The extras' shapes** are built by `build_base_body.py` (`RACE_SHAPES`):
    the dwarven build from MPFB targets; the elf ears and the heavy brow are
    sculpted by the script, because MPFB's pointed-ear targets move the tip
    by 2 cm at most, its brow target makes a sharp shelf when pushed further
    and its forehead targets move the cranium. The ear sculpts move only
    the upper ear, fading out where it joins the head; the brow sculpt
    pushes the face around the eyebrows forward and down, fading with the
    distance from them. All of them keep to the cranium rule.
  - **Changing race** (`CharacterAppearance.set_race`) keeps as much of the
    look as the new race allows: each slider moves to the nearest value in
    the new race's range, and the race-only sliders the new race does not
    have go back to their defaults. `CharacterAppearance.preset(race)`
    starts from a race's preset; the creator (#38) offers it on Reset,
    and when a race is picked while the look is still the old race's preset.
    Within a race's range there are still no guard rails.
  - **The same clips for every race**, at the same movement speed. The walk
    and run play at the speed that matches the body's stride (#47; see
    Animation below), so a dwarf, with its shorter legs, walks and runs with
    quicker steps.

![The human, elf and dwarf presets side by side, and their faces](images/races.jpg)
![The dwarf preset walking (top) and running (bottom)](images/races_dwarf_moving.jpg)

- **A deep character creator** on New game (#38), with fine face sculpting.
  It has **no guard rails** against ugly results: making a good-looking
  character is part of the challenge. The look stays stylised through the
  materials, textures and base mesh, not by limiting the sliders.
  `scenes/ui/character_creator.tscn` (`CharacterCreator`), between the main
  menu and the village:
  - **Preview**: the live, blend-shaped base body on a turntable in a
    `SubViewport` of its own, with the shared world environment and a
    `SunCycle` on a clock of its own. It fills the screen behind the
    window, shifted so the character stands in the middle of the part the
    window leaves free. Drag turns it; the wheel zooms from the full body
    to a face close-up (framed from the posed head bone and the head size,
    from a little below, as the idle bows the head a little). The
    close-up follows the posed head bone on every frame with no lag, so the
    face stays still on screen while the idle moves the body; the
    full-body view eases to the idle's sway. Any change to the look snaps
    the framing to the new shape at once; only the zoom itself eases. The view
    bar under it picks the light (**Day**, the sun at 12:30, or
    **Evening**, at 18:36) and jumps to **Body** or **Face**.
  - **The window** ("Create Character", a `BvWindow`) has tabs: **Origin**
    (the name, at most 32 characters, and the race: human, elf or dwarf),
    **Body** and **Face** (one brass range slider per entry in
    `sliders.json`, under its group's heading, the face in its
    sub-groups; each group has Random and Reset), **Hair** (#43: a list of
    the hairstyles and one of the beards, side by side, each a `BvList`
    with **None** first; any race may wear any; Random and Reset) and
    **Colours** (skin,
    eyes and hair, each a colour picker for any colour and a row of
    swatches: the skin shades, eye colours and hair colours
    `CharacterAppearance.random` picks from; Random and Reset). Under the
    tabs, Randomise all and Reset all (every slider, the colours, the
    hairstyle and the beard; Reset all leaves no hair).
    Only the sliders the race has show, each over the race's range, with
    its value beside it.
  - **Picking a race** keeps as much of the look as the new race allows
    (`set_race`), except when the look is still the old race's preset:
    then it becomes the new race's preset, so picking a race first shows
    that race. The colours, the hairstyle and the beard are kept either way.
  - **Back** (or the close knob, or Esc) returns to the main menu and
    creates nothing; the save on disk is left alone. **Confirm**, once
    there is a name, starts a new game in a game session with the name and
    the look (`SaveSystem.new_game(start)`) and opens the village. There
    the player's `set_appearance` puts a fresh base body baked to the look
    in place of the model, and the village saves it in the `appearance`
    section; a load bakes it again.

![The character creator: the human preset, a randomised elf on the Face tab, its face close-up with chosen colours, and the same elf in the village after Confirm](images/character_creator.jpg)

- **Baked appearance**: outside the creator, the chosen appearance is baked
  into a fixed mesh, so a unique character costs no more to draw than a stock
  model (#36). `CharacterAppearance.bake(model)` replaces each part's mesh
  with a copy that has the shapes baked in and no blend shapes, keeping its
  skinning, materials and levels of detail (the shapes leave the topology
  alone, so the base body's simplified index lists still fit); the moved
  joints and the head scale stay on the skeleton. A baked model animates as
  before but cannot be re-shaped. Baking takes 60–100 ms per character, at
  load time. Measured (#36, 1280×720 on the dev machine's laptop GPU): 10
  walking base bodies take about 0.19 ms of GPU time a frame, 10 baked
  random characters about 0.23 ms, and 10 live blend-shaped ones about
  2.2 ms.
- **Culling a live body** (#53): the renderer culls a skinned mesh by its
  bones' bounds, which the mesh keeps for its unshaped vertices; blend shapes
  do not move them. A shape that moves a whole part (height moves the eyes,
  brows and lashes up to half a metre) leaves that part's bounds behind, so
  in a close-up it was culled. `apply` therefore grows each live part's cull
  box (`extra_cull_margin`) by `CharacterAppearance.cull_margin`: each
  shape's furthest vertex move times its weight, summed, times the head
  scale. A soft gear piece put on a live body gets the same. A baked part's
  bounds fit its shaped vertices, so `bake` sets its margin back to 0.
- **Animation** for the new rig: the Quaternius Universal Animation Library,
  retargeted at import (see [Art direction](#art-direction)). The base body
  walks at 1.6 m/s, a brisk walk for the walk clip, and runs (sprints) at
  6.5 m/s on the jog clip; each plays at the speed at which its feet keep
  pace with the ground (`CharacterAnimations.GROUND_SPEEDS`), so they do not
  slide. A body with other legs has another stride (#47):
  `CharacterAnimations.ground_speed_on` scales a clip's ground speed by the
  body's thigh and shin lengths next to the base body's
  (`CharacterAppearance.leg_scales`), weighted per clip
  (`STRIDE_THIGH_SHARES`). The clips keep their joint rotations on any body,
  so a planted foot's speed is the sum of what the thigh's and the shin's
  swing give it; the weights are fitted to the planted-foot speeds of 17
  bodies, the walk's within 6.3% and the jog's within 2% (refitted for the
  retarget of #155, and #165). A foot is planted in the same frames on
  every body, the ones where the base body's foot is at its lowest: the
  foot turns the same way on any legs. Picked again on each body by the
  foot's height, the frames moved with its proportions, and since the
  jog's planted ankle speeds up through the stance, the jog of every body
  at height −1 or +1 measured 7-13% faster than the fit (#165). The hips'
  height alone does not do: it predicts the walk but misses the jog by
  over 40%, where the thigh's swing works against the shin's while the
  foot is down.
- **Movement speed per body** (#51, decided): shorter legs walk and sprint
  slower. A body moves at the base body's speeds times the square root of
  its leg length (hip to ankle) next to the base body's
  (`CharacterAppearance.speed_scale`, from its `leg_length_scale`):
  the Froude rule, under which bodies of one build but another size move
  with gaits that look alike. Short legs still step a little faster than the
  base body, but far less than at one shared speed, where the dwarf preset
  walked at 2.5× the walk clip's rate and the shortest legs the sliders make
  (leg length and height both at −1) at 3×, which the owner judged too fast
  in the look test. Long legs move a little faster. The look test,
  `tools/render_walk_look_test.gd`, renders the base body, the dwarf preset
  and those shortest legs walking and then sprinting through the village,
  seen from the side and from the game's camera, as frame sequences, with
  each one's speed and steps per second; tune the rule with it. The
  player's walk and sprint follow it (`Player.body_speed_scale`), and so,
  since #103, do a base-body NPC's walk and wander: the `Npc` speeds (walk
  2 m/s, wander 1 m/s) are the base body's, and it moves at them times the
  same scale (`Npc.body_speed_scale`, which sets the navigation agent's
  `max_speed` too), so a dwarf villager walks like a dwarf player. A
  KayKit stand-in keeps those speeds.
- **NPCs use the same system** (#41, built): the same body, sliders, races
  and gear. An NPC sheet's `body` gives the look and the worn gear, the
  spawner builds the NPC from it, baked like the player (see
  [NPCs in the village](#npcs-in-the-village) and
  [World data](#world-data)).

![Eight appearances from the sliders debug scene: five random, all sliders at −1, all at +1, and a stocky one](images/character_sliders.jpg)
![Walk frames of a random appearance: the knees bend where its long legs have them](images/character_sliders_walk.jpg)
![One face with brown and with blue eyes: the eye colour changes the irises only](images/eye_colors.jpg)

### Gear

Decided on 2026-12-12. Fitting is **built** (#39): chest, head and weapon
pieces that follow the body sliders, with placeholder pieces and a debug
scene. **Equipment slots** that tie gear to items are built too (#40): a
worn base type names its gear piece, and the player wears gear items in the
chest, head and weapon slots, in the item's colours (see
[Items](#items)).

- Crafted gear **shows on the character**. The first slots are **chest, head
  and weapon**.
- A gear piece is its base type's mesh plus **3 tint channels** (primary,
  secondary, trim), like dyes. This extends the single `tint` that
  [items](#items) carry: an item's tint is its primary.
- Every soft gear piece carries the body sliders' shape keys, made in Blender
  with Surface Deform, so it fits any body the creator can make. The body and
  its gear are driven by the same slider weights.
- Gear **hides the body zones it covers**. A head piece declares whether it
  hides the hair, the ears or the face.
- Chest pieces stop at the hip for now: no long coats or robes.
- Weapons are rigid and attach to the hand bone at a normalised grip point.
  The hand closes round a held weapon's handle, and when not fighting it
  carries the weapon pointing down along the leg (#56). A weapon as tall as
  its bearer (a staff) is carried upright instead, like a walking staff
  (#70).
- Whether an NPC can `give_item` gear it is wearing, and whether gear given to
  an NPC is worn, is an [open question](#open-questions).

**Fitting a piece.** [`tools/blender/fit_gear.py`](../tools/blender/fit_gear.py)
makes a piece in two steps (#73):

1. **Prepare** (once, when the piece is modelled): from the modelled mesh
   and its spec (id, name, slot, zones, hides, finish and tints), it turns
   a weapon to the convention (below), unwraps the piece and bakes
   `assets/gear/<id>_albedo.png` and `<id>_mask.png`, and keeps the
   modelled piece, unfitted, as `assets/gear/src/<id>.glb` (with its UVs)
   and `src/<id>.json` (its spec and a weapon's measures). These are the
   piece's authored content: approved, they are frozen. `src/` has a
   `.gdignore`, so Godot doesn't import it.
2. **Fit** (rerunnable): from `src/`, it fits the piece to the base body
   as it is now and writes `assets/gear/<id>.glb` and its sidecar
   `<id>.json`. It never models the piece again or touches its textures,
   so after a change to the base body every approved piece is refitted
   with one command, `tools/blender/run.sh tools/blender/fit_gear.py --all
   --force`.

`fit_gear.py --mesh FILE --spec FILE.json` prepares and fits a piece
modelled elsewhere; without `--mesh` it fits again pieces already in
`src/`. The slot decides the kind:

- **Soft** (chest):
  - Skin weights come from the base body through a Data Transfer, cleaned,
    limited to 4 bones and normalised.
  - The piece gets one shape key per body shape that moves it, race shapes
    included, through Surface Deform on the shaped body. A shape that moves
    the piece more than 1.5× as far as it moves the body (plus 5 mm) fails
    the fit. So does a vertex more than 10 cm from the body.
  - The piece's binds are the body's, in the body's order.
- **Rigid** (head): left in the neutral head's space. The tool reports how
  far each shape pushes the visible head out under the piece.
- **Weapon**: the tool finds the long axis (from area-weighted samples of
  the surface) and the grip end (the rounder end). The handle is the run
  from that end that stays as thin as the narrowest slice. The weapon is
  turned to the convention, and the sidecar gives `grip_from_end` and
  `length`.
  - **Convention**: grip at the origin; the long axis along +Y (glTF and
    Godot axes), from the grip to the tip; the widest direction across the
    weapon (a blade's edge) along ±Z.
  - A weapon's spec may give its **carry**, `{"down": 50}`: carried, it
    points forwards, that many degrees below the horizontal (50 when left
    out). The sidecar keeps it. The sword's is 50; the shorter hammer's
    is 55.
  - Or `{"upright": 10}` (#70): carried upright like a walking staff, its
    head leaning that many degrees forwards. The carry is chosen by the
    piece, in its spec and sidecar, so any long-hafted piece can use it.
    The staff's is 10. Such a weapon's sidecar also gives `handle_length`,
    how far its handle runs from the grip end, as the hand slides along
    it (below).

The textures are baked in Cycles: the diffuse colour, ambient occlusion and
a tint mask, flattened into soft painterly bands. The mask's R, G and B are
the primary, secondary and trim channels.

**Placeholder gear.**
[`tools/blender/build_placeholder_gear.py`](../tools/blender/build_placeholder_gear.py)
models nine CC0 pieces by script, and prepares and fits each one through
`fit_gear.py`:

| Piece | Slot | Hides | How it is modelled |
|---|---|---|---|
| Leather jerkin | chest | torso, shoulders | Cut from the body's faces, with short sleeves; it stops at the hip. Lacing, hem and cuff bands. |
| Iron breastplate | chest | torso | Sleeveless, with a belt and rims. |
| Cap | head | hair | — |
| Headscarf | head | hair | Covers the tops of the ears; a hem band, and a knot with two tails at the nape (#41, for Marta). |
| Open helmet | head | hair, ears | Has a nasal. |
| Full helm | head | hair, ears, face | Has a painted eye slit. |
| Sword | weapon | — | Modelled from primitives. |
| Hammer | weapon | — | Modelled from primitives. |
| Staff | weapon | — | About 1.6 m: a tapered wooden haft (primary) with a cloth wrap where the hand holds it, a knotted head with four leaves (secondary) round a crystal (trim). Carried upright (#70, for Elowen). |

- The chest pieces are shells cut from the body's own faces along planes.
  They are smoothed, alternating with pushes outward, so they drape over
  hollows instead of following them, and then thickened.
- The head pieces are a sphere shrink-wrapped onto the head.
- The painted bands (hems, cuffs, the lacing, the belt, rims, the eye slit
  and the crest) are cut into the finished shell before they are painted.
  Each band edge is cut along a plane, or for the rims (the breastplate's,
  and the open helmet's and full helm's) along a set distance from the
  shell's edge, so the edge is a smooth line across the faces rather than a
  staircase of whole faces. The helmets' rims are measured from the edge
  where the wrap onto the head put it, not from the plane the sphere was cut
  along: the wrap lifts the lower edge above that plane.

**At run time** (`scripts/characters/`):

- `GearPiece` loads a piece from its sidecar, checks the sidecar, and
  gives the mesh with a copy of its finish's material: `gear_cloth.tres` or
  `gear_metal.tres`, on `scenes/characters/painterly_gear.gdshader`.
- `CharacterGear` puts pieces on a base-body model, one per slot:
  - **Soft**: a `MeshInstance3D` on the skeleton that uses the body's skin.
    Its blend shapes take the weights `CharacterAppearance.apply` gives the
    body. `bake` bakes it with the body, and a piece put on a baked model is
    baked at once.
  - **Rigid**: a `BoneAttachment3D` on the head. The piece is placed by the
    unshaped body's head bind pose, then scaled and moved about the head
    joint by the summed head fit of the applied weights. So it follows the
    head joint, the head-size bone scale and the cranium changes.
  - **Weapon**: a `BoneAttachment3D` on the right hand, with a `Grip` node
    in the palm. The grip sits 85% of the way from the wrist to the middle
    knuckle and 2.5 cm towards the palm. The weapon's +Y runs across the
    palm from the little knuckle to the index knuckle, slanted 40° towards
    the fingers, as a closed hand holds a handle; its +Z runs along the
    hand.
  - **Holding** (#56): wearing a weapon also puts a `WeaponHold` on the
    skeleton, a `SkeletonModifier3D` layered over whatever clip plays:
    - The fingers close round the handle, its radius measured from the
      mesh where it crosses the grip. All three joints of a finger bend
      together until a phalanx meets the handle; that joint and the ones
      before it stop, and the rest close on. The thumb closes over the
      other side. The fist is worked out from the hand's rests, so it fits
      any hand.
    - Every frame, the wrist bends the fist towards the little finger (up
      to 40°) or the thumb (up to 20°), so the weapon points as near as it
      can to its carry. Standing, it comes within 15° of the carry; while
      walking, it stays below the horizontal as the arm swings. It bends
      no further than keeps the weapon's lowest point 5 cm off the ground
      under the feet, so a dwarf holds the sword higher. That point is the
      lowest corner of the mesh's convex hull, not the end of its axis: a
      hammer's head sticks out to the side of it (#74). The wrist does not
      twist the hand: that turns a sword's guard into the thigh.
    - In the animation library's idle and walk, the hand hangs with its
      back to the thigh, so the fist holds the weapon clear of the leg.
    - Before the wrist bends, the arm is kept low enough for it (#58). The
      run swings the upper arm far back and lifts the forearm in front of
      the chest, past what a wrist can turn back. So past 35° from
      straight down, the upper arm's swing is eased in (never past 45°),
      and then the elbow opens until the forearm, too, is within 35° to
      45° of straight down. The arm still swings, less far, and the hand
      stays by the hip. The idle is left as it is, and the walk all but.
    - And the weapon is kept from pointing across the front of the hips
      (#63). As the run swings the arm forwards, the clip turns the palm
      down, and the wrist alone would leave the weapon pointing up to
      about 35° across the body, towards the other leg. So when it points
      more than 15° in from the body's side plane, the upper arm turns
      outwards (up to 30°) about the upright through the shoulder until
      it doesn't.
      That swings the hand out a little and the weapon's heading round
      without lifting it: turning the arm about its own line, or rolling
      the forearm, lifts it (the dwarf's weapon came above the
      horizontal). It changes neither arm's angle from straight down, so
      the eased swing above holds. The walk stays within 15° (about 11°
      at most), so it is left as it is.
    - A weapon carried **upright** (#70) is held like a walking staff
      instead, over every clip (idle, walk, run): the clip's arm is
      replaced. The upper arm hangs 10° back and 30° out from straight
      down. The hand turns so the weapon points up, leaning its carry
      forwards, with the knuckles forwards and the palm's normal square
      across the body, and the forearm turns with the hand, keeping the
      wrist's rest bend. So the forearm rises forwards to a fist at about
      chest height. Each frame the wrist goes to the same height above
      the soles, ahead of and beside the shoulder wherever the clip puts
      the shoulder, and the upper arm and elbow reach it (two-bone IK). So
      as the body bobs the weapon stays put, and its foot never dips.
    - The weapon slides along its axis in the fist so its lowest point is
      4 cm above the soles. The fist stays 5 cm short of the handle's end
      (`handle_length`), below the head; on a tall body, the wrist goes
      lower instead. The fingers close on the haft where the fist holds
      it. So the elf's fist is lower than the human's, and the dwarf's
      staff stands well above his head. The 30° keeps the staff clear of
      the run's swaying head and the dwarf's wide stance.
  - `apply` refits the head piece, the grip and the fist for a new look.
- Wearing a piece sets the zones it hides on the body and underwear. Hiding
  the face also hides the eyes, brows and lashes, and the beard. Hiding the
  hair hides any node on the skeleton named `Hair*` (the hairstyle). Taking
  the piece off shows them again. So the full helm hides the hairstyle and
  the beard, and the cap, the headscarf and the open helmet only the
  hairstyle ([Hair and beards](#hair-and-beards)).
- The three tints are per-instance shader parameters (`tint_primary`,
  `tint_secondary`, `tint_trim`), mixed in through the tint mask.

**Debug scene.** `scenes/debug/gear_fitting.tscn` has a race picker, Random,
Reset, Walk and one toggle per piece. Turning a piece on takes off the other
piece in its slot.

**Clipping.** The tests check that no body shows through a chest piece at
the three race presets, standing and walking. The check (`GearClipping`,
in `tests/`) skins the body and the piece on the CPU. A shown body vertex
counts when the piece's outer surface lies under its skin. These cases are
reported, not failed:

- Where the arm meets a sleeve's cuff or an armhole as it moves (up to
  about 2.5 cm deep, hidden by the arm).
- Any clipping on extreme bodies: the owner judges those from the
  screenshots.

The weapons get a check of their own (`GearClipping.weapon_through`): every
edge of the held weapon is cast against the body, in the pose the
`WeaponHold` gives the hand; the hand's own faces are skipped, since the
fist holds the handle. At the three race presets, through idle, walk and
run, neither weapon passes through the body or reaches the ground, and
walking and running it stays below the horizontal and points no more than
15° across the front of the hips. The staff stays upright through all
three, clear of the body, its foot off the ground and the fist at about
chest height (#70). A short-legged dwarf (Brannoc's build) walking keeps
the hammer's head off the ground too (#74). The check casts only against
the posed body's faces, not into the physics world, so a staff's foot near
the ground does not meet the world.

Both checks scale the faces and their rays up by 100 before they test one
against the other (#210). Godot's segment-triangle test takes a segment for
parallel to a triangle when a product of the segment's length and two of
the triangle's edges is below an absolute epsilon, so at their own size
most of the centimetre rays went through the body's 5 mm faces unseen.

Known gaps:

- On extreme bodies, the full helm shows the jaw below its rim.

![The three outfits, front and back, on the human, elf and dwarf presets (rows)](images/gear_presets.jpg)
![The player in the village wearing a crafted jerkin, an open helmet and a sword](images/equipment_village.jpg)

### Hair and beards

**Decided on 2026-12-20 (#179): hair is made procedurally**, as sculpted
clumps and braids swept along guide curves over a scalp cap, with a data file
per style. It replaces the hair cut from AI busts (#43). The first three
styles are in the game since #203, the beards since #205
([Procedural beards](#procedural-beards)), the short and cropped
hairstyles since #204 ([Short procedural hairstyles](#short-procedural-hairstyles))
the tied-up ones since #220
([Tied-up procedural hairstyles](#tied-up-procedural-hairstyles)) and the
long or braided ones since #221
([Long and braided procedural hairstyles](#long-and-braided-procedural-hairstyles)):
no hairstyle is cut from a bust any more, and #206 retired the bust cut
([below](#the-bust-cut-retired)).

- **Why not the bust cut**: image-to-3D fuses hair and mannequin into one
  surface, so the cut left holes, jagged edges and patches of mannequin, and
  each style needed hints of its own.
- **What was compared**: on three hard styles (long receding hair, a side
  braid, a wild mane), an AI bust on a bright blue mannequin, cut by its
  colour, against procedural clumps. Both were better than what the game had.
- **Why procedural**: it can still be improved, where the AI busts are
  probably as good as that method gets (the owner's review). The colour cut
  itself worked on all six busts, but the side of the hair the image doesn't
  show is made up, a style doesn't always come out as asked, and the hair is
  no longer than the bust. A data file gives the style it describes, at any
  length, the same every time, without a GPU.
- **What was improved first** (#202): in #179's prototypes all the hair at the
  front streamed to the back, which left a very big forehead. Now a style's
  guides can start behind the hairline and come down over it, or run from a
  parting across the forehead, so it can have a fringe, side-swept hair and
  loose locks. Clumps curl, lean together into bigger locks, and differ in
  width, length and strands. The hairline, the roots and the tips thin out
  strand by strand instead of ending in an edge. The owner approved the look
  on 2026-12-20 ("hair is good!"), with the triangle budget below.
- **The known defects fixed in the tool** (#213), after the owner saw the
  three styles in the game ("look ok generally, but fix the known defects
  first"), so the styles still to come gain from it too. The owner approved
  the three styles after these fixes on 2026-12-21 ("they are all good so
  far"); #215 rebuilt them without changing the look (it renders the same)
  and marked them `approved`:
  - *Settling*: once a style's clumps are made, they are settled layer by
    layer (in a layer, those that stand further off over those that lie
    closer; `hair_clumps.settle()`). A vertex that lies under the skin or a
    chest piece is moved 2.5 mm off it, its clump's edges too: the edges of
    wide locks dipped under the breastplate's collar. A vertex that lies
    under a clump settled before it (by less than its own clump's
    thickness) is moved 1.5 mm over it: wavy locks that crossed cut through
    one another in a stepped seam. Only the vertices move, eased along and
    across the clump, not its line, so the hair keeps its shape.
  - *Roots on the scalp*: a clump's lift off the head grows from nothing over
    its first 3 cm, wherever along its guide it begins; a clump that began
    partway along a guide that stands off the head began in the air, and
    stuck up off the crown. Its strands begin from none at the root, so
    where clumps begin side by side (a parting) no row of strands shows.
  - *The hairline*: the scalp cap's faces are split twice more along the
    hairline (LOD0): the cover is drawn between the vertices, and on the
    cap's wide faces the line the hair thins out along showed as steps.
  - *Tips*: a layer's `"tip"` says how much of its width a clump keeps at
    its very end; more, with more `"fray"`, ends a lock in a brush of
    strands rather than a point (the mane's fringe: `"tip": 0.6`).
  - *The braid* grows out of the hair gathered into it, instead of starting
    at its full width in a knob.
  - *The rim light* lights the hair's own colour in the strand shader,
    instead of adding a pale colour of its own: on dark hair it was several
    times as bright as the hair, and the top of the head, seen from the side
    or from above, showed a pale, flat wedge.
  - The styles' own: the mane's flyaways stand less far off, its fringe
    closes the forehead on the right, and the hair it lays under the rest
    is lighter; the side braid's sweep on the right is fuller, its braid
    starts lower and its fine hair at the nape is lighter and softer; the
    receding hair's locks over the shoulders are fuller and as long on
    either side.
- **The tool**: [`tools/blender/build_hair.py`](../tools/blender/build_hair.py)
  builds each style from its data file in
  [`tools/blender/hair/`](../tools/blender/hair/) (`<id>.json`; the fields are
  described in the headers of `hair_scalp.py`, the scalp cap and the
  hairline, and `hair_clumps.py`, the clumps and braids) and writes
  `assets/hair/<id>.glb` and its sidecar `<id>.json`, like every asset tool
  (`--only`, `--all`, `--force`, the [manifest](#asset-lifecycle)). All the
  styles share one strand texture, `assets/hair/hair_strands.png` (its own
  asset, `hair_strands`, `approved` by the owner on 2026-12-21, #229). A style may name the old ids it `"replaces"`: the
  sidecar keeps them, and a save, an NPC's sheet or the creator that names
  one gets the new style (`HairStyle.canonical_id`), which is saved under its
  own id. The helpers the hair tools share (the base body, its surface and
  weights, the shapes' transfer, the chest pieces) are in
  `tools/blender/hair_body.py` (#203).
- **Long hair moves with the body by skin weights** (#203). Above the chin
  (1.64 m on the neutral body) a vertex follows the head bone alone, so the
  hair on the head is rigid there, as a hat is; from the collar (1.49 m) down
  it follows the skin nearest it, by that skin's weights for the neck, the
  spine and the collarbones only, smoothed along the hair; in between, the
  one eases into the other. So, turned, the head takes the hair on it along
  and leaves the hair lying on the back and the chest where it lies; an arm
  swinging past doesn't drag the hair with it. Every body shape that moves
  the skin under the hair moves it too (each vertex as its nearest skin
  over the head, neck, torso and shoulders, smoothed), so it follows the
  race shapes and the head, neck, shoulder and chest sliders; and
  `build_hair.py` keeps the clumps off the outermost chest piece in
  `assets/gear/` over the torso and shoulders, as it does a beard's, so
  hair lies on a breastplate. Why not bones of its own (or
  physics): the engine animates no secondary bones, every animation would
  have to drive them, and the body's own weights already say how the skin
  under the hair moves; why not rigid on the head: hair on the shoulders
  would cut through them as the head turns.
- **The hair rides the joints the shapes move** (#215). `CharacterAppearance`
  moves the skeleton's joints with the body shapes (each shape's joint
  offsets in `blend_shapes.json`) and gives the body and the gear a
  fitted skin whose bind poses take the move back out, so their shapes
  carry the whole move and a mesh does not move twice. Every style (the
  beards too, since #205) rides the joints instead, and its sidecar says
  `"rides_joints": true` (see "One format" below): `CharacterHair`
  gives it the unshaped body's skin (`CharacterAppearance.original_skin`),
  which `apply` leaves on it (`CharacterAppearance.META_RIDES_JOINTS`), so
  skinning carries each vertex by its bones' joint offsets, weighted by its
  skin weights; and `build_hair.py` keeps in each shape only what is left
  of its move once that is taken out (where it is more than 0.2 mm). The
  shapes that only move the joints under the hair (leg length, foot size)
  drop out, and the others shrink to the vertices the joints do not carry
  far enough: a style's shapes store about half the vertices (the mane's
  levels 429,000 to 234,000), and the files are a third smaller again
  (`hair_receding_long` 3.27 to 2.31 MB, `hair_side_braid` 2.92 to 1.97 MB,
  `hair_wild_mane` 4.78 to 3.21 MB). A vertex one bone carries (all the hair
  above the chin) lands exactly where it did. One that several bones share
  lands where it did while they turn alike, as in the pose the hair is
  sculpted in; the game's rest and animations turn the neck, the spine and
  the collarbones a little apart, so there it lands up to 0.8 mm (the elf)
  or 2.6 mm (the dwarf, walking) off, 0.1 to 0.35 mm on average, which no
  render shows. In its own space such a mesh no longer stands where it is
  drawn, so code that measures it there adds the joints' move: `NpcBody.top`
  (the nameplate's height) moves the hair by the head joint's
  (`CharacterAppearance.joint_move`). The joint offsets are translations only: the cranium's
  scale (`"head"` in `blend_shapes.json`) stays in the shapes, as taking it
  out made the ears' shapes bigger.
- **What the tests hold it to** (`tests/assets/test_long_hair.gd`): on the human,
  elf and dwarf presets, standing, with the head turned 45 degrees either
  way and at four points of the walk, in each chest piece: at LOD0 at most
  0.5% of a style's vertices lie more than 3 mm under the skin, and at most
  5% under a chest piece (measured: 0.38% and 4.5%, the latter the
  receding hair along the breastplate's collar on the dwarf, nearly all
  of it within 1 cm of the plate's surface). LOD1 and LOD2, drawn from 3 m
  and 12 m, may have more (0.5% and 12%, 2.5% and 15%); at either end of
  the neck, shoulder and chest sliders it keeps LOD0's limits. Under the
  iron breastplate's collar, the case #213 fixed, the limits are tighter:
  at LOD0 at most 0.5% as built (the bind pose) and 1.5% standing (measured
  since #215: 0.22% and 1.00%, both the receding hair on the dwarf; #213:
  0.20% and 1.01%; before, 0.99% and 3.3%). What is left standing comes of
  the pose: below the collar the hair follows the spine and the
  collarbones, the breastplate the arms too.
- **The strands need a shader of their own**:
  [`scenes/characters/painterly_hair_strands.gdshader`](../scenes/characters/painterly_hair_strands.gdshader)
  (`assets/hair/hair_strands.tres`, every style's material: its sidecar
  says `"strands": true`). It takes the hair colour as the bust cuts' shader
  did: the strand texture is painted in neutral greys, and the albedo's
  light and dark, divided by its mean luminance (the sidecar's `"shade"`),
  times the hair colour, is the colour. The share of the strands that is there is in the vertex colour's
  green, and which go first is in the strand texture's alpha. The surface is
  cut, not blended (an alpha scissor with alpha to coverage), so its edges
  need MSAA. The game draws 3D with 4× MSAA unless the player sets
  otherwise ([Anti-aliasing](#anti-aliasing)). **Without MSAA the hair falls
  back** to a plain cut at half cover (#212): alpha to coverage would cut the
  strands thin and ragged there. The cut's clean edges are what FXAA and SMAA
  can smooth; a dithered cut was tried, and they left its dots. Stubble far
  off, drawn as a share of the skin, keeps that share of its pixels. The
  shader reads the level from the global uniform `msaa_samples` (1 without
  MSAA), which `GraphicsApplier` sets with the player's setting.
  A clump's inner side is lit as its top, less the sky's light and without
  the rim light, which lit it pale (#203). The rim light lights the hair's
  own colour rather than adding one of its own (#213). Where the vertex
  colour's blue is 0 (elsewhere it repeats the red, the occlusion), the
  strands are short dots instead (#222): stubble and the buzz cut. Each dot
  is a short stroke along the strands, in a cell of its own, in its own
  tone; the cover says how many there are and how large, from a few small
  specks to dots that fill their cells. Far off, a dot under a pixel was
  kept by the pixels that meet it, and twinkled as the head moved; since
  #226 the dots there give way to blocks of 2 by 2 pixels drawn as the
  share of the skin they cover (see "The look fixed (#226)"). Fading the
  dots into a partial alpha does not work alone, as the alpha scissor (and
  the engine's alpha-antialiasing edge before it) cuts a surface that is
  evenly under half to nothing.
- **Levels of detail**: a style's `.glb` holds `<id>`, `<id>_lod1` and
  `<id>_lod2`, each skinned to the body; `CharacterHair` wears them as one
  `Hair` node with a mesh per level, each drawn over its stretch of distance
  by its visibility range (`HairStyle.LOD_DISTANCES`: LOD0 to 3 m, LOD1 to
  12 m, LOD2 beyond, a 25 cm margin blending the hand-over), as the trees'
  LODs are. The import makes no LODs of its own (`meshes/generate_lods`
  off).
- **Triangle budget** (proposed in #202, approved by the owner on 2026-12-20
  with the look): LOD0 at most 25,000, LOD1 8,000, LOD2 2,500. Every level is
  made from the same clumps, with fewer rings and faces, and LOD2 with half
  the clumps, wider. LOD0 is for close-ups (the creator, a conversation); at
  the player camera's distance (3.5 m) LOD1 already looks the same.

  | Triangles, cap included (#213) | LOD0 | LOD1 | LOD2 |
  |---|---|---|---|
  | `hair_receding_long` | 16,674 | 4,673 | 1,348 |
  | `hair_side_braid` | 14,672 | 4,234 | 1,602 |
  | `hair_wild_mane` | 23,760 | 7,328 | 1,986 |

  A clump gets at most 44 rings at LOD0 (48 until #213, when the cap's finer
  hairline took the mane's last triangles).

- **The files are quantized** (#211). Most of a style's `.glb` is its body
  shapes (33 to 65 of the body's 95, each level of detail its own), and the
  shapes that move the whole body (height, weight, the legs' and the
  torso's length, `dwarf_build`) move every vertex. `build_hair.py`
  therefore stores, by
  [KHR_mesh_quantization](https://github.com/KhronosGroup/glTF/blob/main/extensions/2.0/Khronos/KHR_mesh_quantization/README.md)
  (`tools/blender/glb_quantize.py`), each shape's moves as sparse signed
  16-bit integers (a step of 0.03 mm, so a move is off by at most 0.015 mm
  an axis), and the normals and skin weights as 16-bit integers too, as
  fine as what Godot keeps of them. The rest is as Blender writes it. The
  files are a third smaller (4.3, 4.0 and 7.1 MB became 3.0, 2.7 and
  4.9 MB; 40% less in git, which compresses them) and the game reads the
  same hair, to 0.03 mm. Godot 4.8 decodes these types but does not list
  the extension, so it refuses such a file unless a `GLTFDocumentExtension`
  claims it: `KhrMeshQuantization`
  ([`scripts/gltf/khr_mesh_quantization.gd`](../scripts/gltf/khr_mesh_quantization.gd)),
  registered for the import by the editor plugin
  `addons/khr_mesh_quantization/` (enabled in `project.godot`; a headless
  `--import` loads it too), and by code that reads such a file itself
  (`KhrMeshQuantization.ensure_registered()`). The other ways the issue
  named were measured on the three styles and left: dropping short moves
  saves little (5% at 1 mm, as the big shapes move every vertex by
  centimetres), and dropping those under a pixel where each level starts
  (4 mm for LOD1 at 3 m) saves about 12% but leaves a pixel-wide tear where
  a moved vertex meets an unmoved one. Moving the hair with the joints the
  shapes move, keeping in its shapes only what is left, changes how the
  game skins the hair, and came after (#215; see "The hair rides the
  joints the shapes move" above).
- **The renders**: `tools/render_hair.gd` draws each style as the game wears
  it, on the three presets, bare-chested and in each chest piece, standing,
  with the head turned, walking and from the player camera's distance, for
  the owner's review; with `--sheet closeups`, the head up close (the
  fringe, the hairline, the temple, the crown, the nape and the collar),
  bare-chested and in the iron breastplate (#213); with `--sheet overview`,
  every procedural hairstyle (or those `--only` names) on one sheet, a row
  each, from the front, three-quarters, the side and the back on the human,
  the elf and the dwarf presets, bare-chested (#204), with room above the
  head for a topknot (#220).
- **In the game.** `HairStyle`
  ([`scripts/characters/hair_style.gd`](../scripts/characters/hair_style.gd))
  loads a style from its sidecar; `CharacterHair`
  ([`scripts/characters/character_hair.gd`](../scripts/characters/character_hair.gd))
  puts it on a base body (a `Hair` or `Beard` mesh skinned to the body)
  and colours it: the character's hair colour is a per-instance
  parameter, so every character with a style shares its one material.
  `CharacterAppearance.apply` puts on the look's hairstyle and beard, and
  only swaps a style that changed.
- **One format** (decided in #228): every style is soft and drawn in
  strands; a sidecar must say `"fit": "soft"` and `"strands": true`, as
  `build_hair.py` writes it, or `HairStyle` refuses it. The two formats
  only the bust cuts used were removed rather than kept as supported
  formats, as nothing makes them any more: the rigid fit (a hairstyle on
  the head bone, placed like a head piece by `CharacterGear.head_transform`)
  and the material without strands (`assets/hair/hair.tres`,
  `painterly_hair.gdshader`). Hair rigid on the head stops at the
  shoulders, and a procedural style is rigid on the head above the chin
  by its skin weights anyway (see "Long hair moves with the body by skin
  weights" above). Saves are unaffected: they name ids, which
  `"replaces"` maps. Every style also rides the joints (decided in #231):
  a sidecar must say `"rides_joints": true`, or `HairStyle` refuses it.
  The other way, a style on the body's fitted skin whose shapes carry the
  whole move (as the body's and the gear's do), was removed rather than
  kept, as no style had used it since #215 and `build_hair.py` writes
  only shapes with the joints' move taken out, which on the fitted skin
  would leave the hair behind the body (see "The hair rides the joints
  the shapes move" above).
- **Head pieces hide them** ([Gear](#gear)): the cap, the headscarf and
  the open helmet hide the hairstyle; the full helm, which hides the face,
  hides the beard too.
- **The NPCs** wear the style nearest their `appearance`: Brannoc long
  hair receding from the brow and the braided beard, Elowen long straight
  hair, Marta a top bun under her headscarf.

#### Short procedural hairstyles

Since #204 the short and cropped hairstyles are made by the same tool, each
from its data file in `tools/blender/hair/`, without a bust or a GPU, and are
`approved` since the owner's review (2026-12-21, #223), but those #226
changed were rebuilt and approved again on 2026-12-21 (#229), with the
buzz cut's new stubble (see "The look fixed"). Each replaces a bust
cut, whose id still names it (`"replaces"`), and whose cut files are gone
(triangles since #223, or since #226 for those it changed):

| Style | Replaces | LOD0 | LOD1 | LOD2 |
|---|---|---|---|---|
| `hair_buzz_cut` | `hair_buzz_cut_3` | 11,584 | 928 | 250 |
| `hair_crop_side_part` | `hair_crop_side_part_3` | 14,880 | 2,048 | 554 |
| `hair_slicked_back` | `hair_slicked_back_4` | 10,080 | 2,842 | 854 |
| `hair_tousled` | `hair_tousled_short_1`, `hair_tousled_short_4` | 10,150 | 2,758 | 736 |
| `hair_pixie_cut` | `hair_pixie_cut_2` | 15,600 | 2,192 | 614 |
| `hair_short_curls` | `hair_short_curls_1` | 21,806 | 5,128 | 1,698 |
| `hair_springy_curls` | `hair_short_curls_2` | 23,998 | 5,556 | 1,850 |
| `hair_crest` | `hair_crest_1` | 20,865 | 2,857 | 652 |

- **One tousled style**: the two tousled busts (`hair_tousled_short_1`,
  "tousled", and `hair_tousled_short_4`, "tousled and swept") were nearly
  the same, so they became one style, which both old ids name.
- **What the tool gained** (each a field of the data file, not a case for one
  style; the defaults leave every style before it as it was, file for file):
  - *The cap* (`"cap"`): how far it lies off the scalp, how finely it
    follows it at each level of detail, how fine its strands are across the
    head and along them, how much of them there is and how dark it is. The
    buzz cut is its cap alone, close and fine-grained; the other short
    styles lay their clumps over a cap that shows between them.
  - *Stubble* (`"stubble"`): a second, short cap under the hair, down to a
    hairline of its own, for shaved sides: the crest's middle stands up from
    the stubble on either side. Full cover with a fine grain read as
    buzzed hair; partial cover did not read as stubble, as the strand
    texture's mask runs in streaks along the strands, so a thinner cover
    showed stripes. Since #222 stubble is drawn in dots (below).
  - *Curls that roll up* (a layer's `"roll"`, [radius in cm, turns, from
    where along the clump]): a clump's end winds into a spiral lying on the
    head, for short curls and the springier, tighter ones.
- **The known defects fixed** (#222), after the owner's review of the
  overview and the worn grids, in the tool where they were general and in
  a style's data where they were its own. Each new field is opt-in: every
  style that does not use one builds byte for byte as before (the three
  approved styles, the beards, and the tied-up and long styles but the
  shaved topknot).
  - *Stubble that reads as stubble, and a buzz cut that reads as one*
    (tool, and the data of the crest, the shaved topknot and the buzz
    cut): a cap's or the stubble's `"dots": true` draws its strands as
    short dots, with skin between them (see "The strands need a shader of
    their own"). The stubble lies 1 mm off the skin at 0.42 cover, the
    dots about 2 by 3 mm; the buzz cut is a cap of dots at full cover,
    which fill their cells and leave a little scalp showing, with a
    stippled hairline where the cover fades. It no longer reads as a close
    crop, nor the shaved sides as buzzed hair. The shaved topknot (#220)
    shares the stubble.
  - *Curls that cover the whole head* (tool, and the two curly styles'
    data). A rolled clump ends at its roll, and every clump ran to the
    guide's end, so the rolls sat between 45% and 78% of the guides: a
    ring round the top of the head, the crown only stalks, the nape and
    the forehead plain cap. A layer's `"scatter": true` now spreads its
    clumps' starts evenly over its `"start"` range and across its guides
    (a golden-ratio lattice), and its `"span"` gives each clump a share of
    the guide from where it begins, so that the clumps are short locks
    rooted all over the head, down to the nape and over the hairline. The
    short curls are such locks curling round their own line (`"curl"`):
    loose ringlets, 102 clumps. The springy curls are shorter locks whose
    ends roll up, and a roll's fourth number now stands the spiral up off
    the sheet (75 degrees), a loop over its root rather than a flat whorl,
    which read as a snail: 111 clumps over a darker cap.
  - *The crest's back* (data): its back locks lay out straight back off
    the head and hung off the nape in a bunch; they now lie down the back
    of the head, shorter towards the nape. *The pale dotted line* along
    the base of the spikes was the skin showing through where the
    crest's cap met the full stubble cap; with the stubble in dots it is
    gone.
  - *The side-parted crop's tuft* (data): the guides that cross the front
    of the crown stood 0.9 to 1.4 cm off it; now 0.4 to 1.0.
  - *The tousled fringe* (data) ends in pointed locks of unlike lengths,
    gathered in threes, closer to the forehead, rather than a blunt bowl.
    *Its bright dot* was the skin showing through a gap between clumps,
    behind the ear, where its coarse scalp cap (the LOD's own,
    subdivisions 3) came within 0.1 mm of the skin, one face's middle
    0.07 mm under it: its cap is now finer (`[4, 4, 3]`, 1.5 mm off the
    skin). The tool prints how far LOD0's cap lies off the skin
    (`hair_clumps.cap_clearance()`), and the short styles' must clear it
    by 0.3 mm. The coarse cap meets the skin at the same place on every
    style that keeps it, the approved ones too, under longer hair: that is
    #223.
- **The cap kept off the skin** (#223, in the tool). Wherever the middle of
  a face where the scalp cap is solid would lie less than 0.5 mm off the
  skin (`hair_scalp.CAP_CLEAR`), the tool splits that face's edges and
  places the cap again, up to four times, at LOD0 and LOD1 (`"clear"` in
  `hair_clumps.LODS`; LOD2 is seen from too far for it to show). The cap
  stays at its lift; only where it sagged is it finer. The stubble cap is
  held to the same. Every style that kept the coarse cap now lies at least
  0.54 mm off the skin at LOD0, rather than 0.07 mm under it behind the
  ear: the three approved long styles, the tied-up and long ones and the
  slicked-back crop, at about 30 more triangles at LOD0 and 35 to 50 at
  LOD1 (the crop 6 at each; the tables above and below); the crest's and
  the shaved topknot's stubble, 1 mm off the skin, about 600 more at LOD1. The rest build byte for byte as before. The
  owner had the affected styles rebuilt, the approved ones included, and on
  2026-12-21 approved every procedural hairstyle and beard as they are
  now: all are `approved`.
- **What the tests hold them to** (the asset tests
  `tests/assets/test_short_hair.gd` and the tool's
  `tests/assets/test_build_hair.gd`; the old ids in
  `tests/test_character_hair.gd`): soft, in strands, riding the joints,
  their levels within the budget; the old ids still name them, and all 25
  hairstyle ids the creator offered before #203 still load and are worn;
  head pieces hide them; above the chin they follow the head alone, so they
  stay put on the head as it turns and as the legs' length moves it; they
  follow the head size slider, and over the cranium stay out of the head at
  either end of it (lower, around the ears, its smallest end pulls the skin
  in under any hair, the long styles' too); and on the three presets,
  standing, with the head turned and walking, at most 0.5% of a style lies
  inside the body at LOD0 and LOD1 (2.5% at LOD2), as the long styles. The
  buzz cut lies within 8 mm of the scalp; the crest's sides are stubble, and
  its middle stands at least 6 cm over the crown (on top of the head it may
  reach 22 cm from the cranium's middle, where the others keep within
  18 cm). Since #222: the curls cover every band of the scalp round the
  head, from the nape to the crown; the stubble, the shaved topknot's and
  the buzz cut are drawn in dots and no other hair is; the short styles'
  caps lie at least 0.3 mm off the skin (every style's since #223); and the
  approved styles are what the tool builds, byte for byte.

#### Tied-up procedural hairstyles

Since #220 the tied-up hairstyles are made by the same tool, each from its
data file in `tools/blender/hair/`, without a bust or a GPU, and are
`approved` since the owner's review (2026-12-21, #223), but those #226
changed were rebuilt and approved again on 2026-12-21 (#229) (triangles
since #223, or since #226). Each
replaces a bust cut, whose id still names it
(`"replaces"`), and whose cut files are gone; none stops at the shoulders:

| Style | Replaces | LOD0 | LOD1 | LOD2 |
|---|---|---|---|---|
| `hair_topknot` | `hair_topknot_shaved_sides_2` | 8,162 | 2,384 | 748 |
| `hair_topknot_shaved` | `hair_topknot_shaved_sides_4` | 22,743 | 3,315 | 735 |
| `hair_top_bun` | `hair_top_bun_1`, `hair_top_bun_4` | 10,138 | 3,054 | 892 |
| `hair_braided_crown` | `hair_braided_crown_1` | 14,552 | 3,792 | 1,758 |
| `hair_half_up_knot` | `hair_half_up_knot_3` | 13,266 | 3,835 | 1,052 |
| `hair_high_ponytail` | `hair_high_ponytail_4` | 8,978 | 2,576 | 776 |
| `hair_low_ponytail` | `hair_low_ponytail_3` | 7,572 | 2,211 | 706 |

- **One top bun**: the two top buns of the busts (`hair_top_bun_1`, "top
  bun", and `hair_top_bun_4`, "round top bun", a little looser) were
  nearly the same, so they became one style, which both old ids name.
  Marta's sheet names it; she wears it under her headscarf, which hides it.
- **The two topknots**: the knot and the hair combed up to it all round
  the head (`hair_topknot`), and the same knot over a strip on top, the
  sides and the nape shaved to stubble (`hair_topknot_shaved`, the
  `"stubble"` of #204, as the crest's). Of the busts, the one named for
  shaved sides kept hair down to the ears, and the other shaved them; the
  ids follow the names.
- **The braided crown** is one thick braid round the whole head: over the
  top behind the hairline, behind the ears, round the back above the nape,
  its end over its start; the hair inside and below it is combed into it.
  The bust's was a braid from the parting down one side; the batch asked
  for a braid "wrapped around the head like a crown".
- **What the tool gained** (each a field of the data file, not a case for
  one style; the defaults leave every style before it as it was, file for
  file):
  - *Gathered hair* needs nothing new: a layer whose guides all end at the
    tie (`"p"` points round it). Its clumps keep most of their width to the
    very end (`"tip"` 0.7): ending in points, they left gaps to the sky
    between them where they lift off the scalp to the tie.
  - *Buns and knots* (`"buns"`): hair wound into a round mass about a
    centre and an axis, its size a radius and a height; its clumps wind
    round the axis from its foot up over its top, where they tuck in,
    each a little further in or out, the inner under the outer.
  - *Tails* (`"tails"`): hair that hangs from a tie along a path (a
    ponytail), its clumps spread round the path as far as its radius at
    the tie, at its widest and at its end, each its own length of it.
  - *Ties*: a short round band round a bun's foot or a tail's start,
    painted dark in the hair's colour (as the side braid's tie).
  - A bun's and a tail's clumps are lit and laid out as the mass they are
    part of (out from the bun's axis, the tail's path), not as the whole
    head of hair, whose way out runs along a bun's side.
  - *A braid without a tail* runs the whole path, untied: the crown.
- **Weights and shapes** are the hair's: the knots and the buns lie above
  the chin, so they are rigid on the head; the high ponytail hangs from
  the crown to the nape, nearly all above the chin, so it swings with the
  head; the low ponytail and the half-up knot's hair hang past the collar,
  so the head takes the hair on it along and the hair below the collar
  stays with the chest as the head turns.
- **What the tests hold them to** (`tests/assets/test_tied_hair.gd`; the old ids
  in `tests/test_character_hair.gd`; the tool in `tests/assets/test_build_hair.gd`):
  soft, in strands, riding the joints, their levels within the budget;
  the old ids name them; head pieces hide them; above the chin they stay
  on the head as it turns, as the body walks and as the legs' length moves
  it, and below the collar the hanging hair stays with the chest; they
  follow the head size slider and stay out of the cranium at either end of
  it; on the three presets, standing, with the head turned and walking,
  within the long styles' limits inside the body and in the iron
  breastplate (the hanging styles in every chest piece, and on the
  breastplate's collar, not under it: at most 1.45%, the half-up knot on
  the dwarf, standing; limit 1.5%); the knots and the bun stand over the
  crown, the ponytails hang behind the head, the braid stands off the head
  all round it and the shaved topknot's sides are stubble. Marta wears the
  new top bun.

#### Long and braided procedural hairstyles

Since #221 the last five hairstyles cut from busts are made by the same
tool, each from its data file in `tools/blender/hair/`, without a bust or a
GPU, and are `approved` since the owner's review (2026-12-21, #223), but those #226
changed were rebuilt and approved again on 2026-12-21 (#229) (triangles
since #223, or since #226). Each
replaces a bust cut,
whose id still names it (`"replaces"`), and whose cut files are gone; none
stops at the shoulders but the bob, which is cut at the chin by design:

| Style | Replaces | LOD0 | LOD1 | LOD2 |
|---|---|---|---|---|
| `hair_chin_bob` | `hair_chin_bob_1` | 10,090 | 2,877 | 866 |
| `hair_straight_long` | `hair_straight_shoulder_3` | 21,154 | 6,069 | 1,578 |
| `hair_wavy_long` | `hair_wavy_shoulder_3` | 22,976 | 6,477 | 1,688 |
| `hair_long_braid` | `hair_long_braid_1` | 12,600 | 3,716 | 1,490 |
| `hair_twin_braids` | `hair_twin_braids_1` | 18,940 | 5,653 | 2,192 |

- **The bob**: straight hair from the crown down all round the head, cut
  level at the chin (above the collar, so it is rigid on the head, as the
  short styles), with a straight fringe over the forehead that ends above
  the brows.
- **Long and straight, long and wavy**: the busts' "to the shoulders" came
  of the cut, which stopped there. Both are parted in the middle and fall
  down the back to below the shoulder blades, with locks over both
  shoulders onto the chest. The straight hair is sleek and tucked behind
  the ears, so an elf's long ears show (Elowen's sheet names it); the wavy
  hair falls over the ears in loose waves.
- **The long braid** hangs down the middle of the back, the hair swept back
  from the face and gathered at the nape. The bust's braid lay over one
  shoulder, which is the side braid (#203, approved): a second braid over a
  shoulder would have been nearly the same style, so this one is the braid
  down the back instead. No two of the five were near enough to merge.
- **The twin braids**: parted in the middle, front and back, each half
  combed over the top of the ear into a braid that hangs in front of the
  shoulder, tied near its end; a few fine hairs slipped out in front of
  the ears. The bust's metal rings are ties in the hair's colour, as every
  tie is (the strand material takes one colour).
- **What the tool gained** (a field of the data file, not a case for one
  style; the defaults leave every style before it as it was, file for
  file): a braid's `"mirror"` makes it again on the other side, its
  path's mirror image, as a layer's does: the twin braids are one braid in
  the data. The rest needed nothing new: the long, settled hair over the
  shoulders and the braid are #203's and #213's.
- **Weights and shapes** are the hair's: the bob lies above the collar,
  nearly all of it above the chin; the others hang past the collar, so the
  head takes the hair on it along and the hair below the collar stays
  with the chest as the head turns.
- **What the tests hold them to** (`tests/assets/test_braided_hair.gd`; the old
  ids in `tests/test_character_hair.gd`; the tool in `tests/assets/test_build_hair.gd`,
  the mirrored braid too): soft, in strands, riding the joints, their
  levels within the budget; the old ids name them, and none of the 25
  hairstyle ids the creator offered before #203 names a bust cut any more;
  head pieces hide them; above the chin they stay on the head as it turns,
  as the body walks and as the legs' length moves it, and below the collar
  the hanging hair stays with the chest; they follow the head size slider
  and stay out of the cranium at either end of it; on the three presets,
  standing, with the head turned and walking, within the long styles'
  limits inside the body and in every chest piece (measured at LOD0: at
  most 0.19% inside the body, the straight hair on the elf with the head
  turned; 2.92% in the iron breastplate, the twin braids on the dwarf with
  the head turned), and on the breastplate's collar, not under it (at
  most 0.70%, the twin braids on the dwarf, standing; limit 1.5%); the bob
  ends between the chin and the collar with a fringe over the forehead;
  the others hang at least 15 cm past the collar: the long braid down the
  middle of the back, the twin braids in front of either shoulder, alike,
  and the straight and the wavy hair down the back and over both
  shoulders. Elowen wears the new straight hair, which stays out of her
  head and body with her long ears.
- **The rigid fit** stayed in `HairStyle` and `CharacterHair`, unused,
  until #228 removed it (see "One format" above).

#### The look fixed (#226)

After the owner's review of the procedural hairstyles (#223), what was left
of their look was fixed, in the tool where the cause was shared and in a
style's data where it was its own. The styles it changed (the top bun, both
topknots, the half-up knot, the high ponytail, the bob, the straight and the
wavy long hair, the crest, the springy curls and the tousled crop) are
`draft` until the owner has seen them; every other style and the beards
build byte for byte as before and stay as they were.

- **Buns wound as a rope** (the tool: a bun's `"rope"`, [radius cm, twists
  per turn], now required). A bun's clumps each wound round the mass side
  by side and read as coils stacked up it. They are now the strands of one
  rope, twisted once a turn and wound up the mass from its foot into its
  top, where it tucks in (`hair_clumps.BUN_TOP`); the hair runs across the
  rope. The knots wind one and a half turns and are a little larger (the
  topknots 3.0 by 5.4 cm, the half-up knot 2.6 by 4.6).
- **The high ponytail's speck** under its tie, seen from the side, was the
  sky through a seam between the hair combed up from the sides and from the
  back; the back's first lock now runs on over the side's last.
- **The bob's swirl at the crown** was its whorl, at the back of the crown,
  with the back and side hair rooted below it: the hair now springs from
  the crown and falls from there, the fringe from higher up.
- **The long hair's parting** showed skin where it met the forehead: the
  hairline comes down a little there (at the parting, to 17 degrees up the
  head on the straight hair and 15 on the wavy, from 22).
- **The crest's band** along the base of its strip was the head seen
  between the strip's clumps where they leave the scalp, each thin over its
  first 1.5 cm: the clumps now thicken within 0.4 cm, and the side locks
  are rooted further out, nearer the strip's edges.
- **The springy curls' cap** showed, light, between the curls on blond
  hair: the curls are wider (as wide as the budget allows: 23,998
  triangles at LOD0) and roll over a whole turn, and the cap is finer and
  darker.
- **The tousled fringe** read as even locks of a length: its locks now
  differ more in length, spread and how they end.
- **The stubble shimmered** in motion (the buzz cut, the crest's sides, the
  shaved topknot's): far off, a dot under a pixel was in some frames and
  not in others, so turning the head, the stubble twinkled. Where a dot's
  cell is under `dot_far` of a pixel, the strand shader now draws 2 by 2
  pixels at a time as the share of the skin the dots cover, a little more
  (`dot_far_cover`: each dot is a few hairs that stand off the skin), steady
  from frame to frame (the engine's alpha-antialiasing edge, which makes an
  even alpha all or nothing, is undone over the block). The shaved
  topknot's stubble on dark hair already read as stubble at overview size
  since #222's dots.
- Not #223's sag: the crest's band and the curls' cap were each their own
  cause, and lay well off the skin.

#### Procedural beards

Since #205 the beards are made by the same tool as the hair, each from its
data file in `tools/blender/hair/` (`"kind": "beard"`), without a bust or a
GPU: the goatee, the handlebar moustache, the boxed beard, the short boxed
beard (new: its bust could not be cut, #170, #174), the forked, full, spade
and braided beards and the long wild beard. The owner approved them on
2026-12-21 (#223); #225 rebuilt every one with the fixes below, and the
owner approved them again as rebuilt on 2026-12-21 (#229). #230
rebuilt all nine for its collar fix and set them to `draft`; the owner
had already approved them, so they are `approved` again (#235). The tool's additions are
general, for the hair to come (#204) as much as the beards:

- **Their own frame.** A beard's angles and points are taken from
  `BEARD_CENTRE` (`hair_scalp.py`: in the middle of the jaw, at the
  mouth's height, 5 cm behind the lips), not the cranium's middle, where
  every point of the jaw lay nearly straight below. Rays from there would
  find the inside of the base body's mouth, so a beard sees only the outer
  skin of the face, the head and the neck (`OuterSkin`: the triangles a ray
  out from that point leaves from the outside, and of those the largest
  joined piece).
- **The area it grows on**, in place of the hairline: a `"top"` line (the
  cheeks and the sideburns, from the middle back to the ears) and a
  `"bottom"` line (under the chin and down the throat), each mirrored to
  the other side, and a `"mouth"` band left bare between them (its lower
  and upper edge at each azimuth). Its edge thins out strand by strand and
  wavers in height as well as along it (`"edge"`: `"fade"`, `"ragged"`),
  so the cheek line is soft and not a ruled edge. Since #218 a `"back"`
  line (`[elevation, azimuth]` points from the bottom up) gives the
  sideburns' back edge in front of the ear, which curves forward towards
  the cheekbone instead of running straight down, and `"edge"`'s
  `"soft"` thins the strands out over that many centimetres of skin in
  from where the cap ends, the same on every part of the face, where
  `"fade"`, in degrees, stretched over the cheek's slanted skin into
  2 to 3 cm teeth of strand tips. Since #225 the `"back"` line is a smooth
  curve through its points (drawn straight between them, it read as a
  ruled line), and `"soft_back"` thins the sideburn's back edge out over
  its own, longer distance.
- **The skin cap.** Under the clumps the outer skin itself is the cap
  (`hair_scalp.skin_cap`): its faces within the area, cut along the line,
  lifted off the skin and thinned out to the edge, so no skin shows
  through where the beard is dense. LOD0 splits the faces along the edge
  once more; LOD2 keeps a quarter of the faces (`"skin"` in
  `hair_clumps.LODS`). Since #225 it is drawn in dots where it thins out
  and a little further in (`hair_scalp.EDGE_DOTS`), as stubble is (#222),
  and its strands are finer and shorter than a scalp's (`BEARD_CAP`):
  cut by the cover, its strands ended in a comb of dark tips along the
  cheek, and at the scalp's grain the dots were dashes several
  millimetres long, still in one row. The clumps begin only where the cap
  is solid (`EDGE_CLUMPS`).
- **Weights.** A beard is weighted as the hair is, from lower down: down
  to under the chin (1.56 m on the neutral body) it follows the head bone
  alone, so the face part is rigid on the head; from there to 1.48 m it
  eases onto the neck bone (`neck_01`), which turns half as far as the
  head, and from there to the chest (1.32 m) onto the skin nearest it, by
  that skin's neck, spine and collarbone weights. At first a beard
  followed the skin nearest it all the way down (the head's weight too,
  smoothed, as the bust cuts did): with the head turned, a long beard
  folded where the chin's weight met the chest's, and the braids bent at a
  right angle. In #205 it went from the head straight to the chest
  (1.40 m): it bent, but its lower half swung sideways and the braids far
  out. Through the neck (#218) the lower beard follows the chin round
  with half the swing, the tip staying on the chest. Each vertex is
  weighted, and shaped, as the point on its clump's line before the clump
  waved and curled would be (`hair_clumps.Clump.anchors()`), so a curl
  moves as one rather than each of its turns as the skin nearest it. Its
  shapes and its riding the joints are the hair's (#215), so it follows
  the jaw, chin and mouth sliders, and the neck and chest under a long
  beard. Since #225 a braid hangs (`hair_clumps.hanging()`): where it
  would go onto the body it stays on the neck bone (all of it down to
  half its length, 60% at its end), so with the head turned it follows
  the chin round (its ends by half as far as the chin, where they moved a
  quarter as far) instead of swinging out diagonally from the chin to
  the chest; following the head all the way, it passed through the
  breastplate. And under a body shape a beard's hair slides along the
  skin with its root (`hair_body.transfer_shapes()`, `roots`), pushed out
  only by the skin under it: on the dwarf's short neck a long beard was
  squashed up from the chin to the chest, as the skin nearest it moved,
  and now hangs from the chin. Since #230 a beard follows the head alone
  down to the mouth (1.60 m), not the chin, and eases onto the neck bone
  by 1.52 m and onto the skin nearest it by 1.40 m (`BEARD_HEAD_DOWN_TO`,
  `BEARD_NECK_FROM`, `BEARD_BODY_FROM`); to the side it goes onto the
  skin as much higher as the jaw line is there than under the chin (the
  lowest skin the head carries, which rises from 1.55 m at the chin to
  1.63 m towards the ears; `build_hair.jaw_line()`). Above the mouth
  every vertex stays on the head (a moustache's curled ends too), and so
  does the hair within 2 cm of the skin the head carries, as that skin
  does (`BEARD_FACE_FROM`, `BEARD_HUG`), so the chin doesn't turn out
  through it. Rigid on the head down to the chin, the side of a long
  beard under the jaw swung out over the collar as the head turned and
  dipped behind a chest piece's collar on the dwarf, whose chin nearly
  sits on it.
- **The ids they replaced**: each names the bust cut it replaces
  (`"replaces"`), so a save, an NPC sheet or the creator naming
  `beard_goatee_4`, `beard_handlebar_moustache_3`, `beard_boxed_short_3`
  (now the boxed beard), `beard_forked_1`, `beard_full_round_2`,
  `beard_spade_4`, `beard_twin_braided_2` or `beard_wild_long_2` wears the
  new one, saved under its own id. Brannoc wears the braided beard.
  Their bust cuts are gone from `assets/hair/`.
- **Triangles** (within the hair's budget):

  | Triangles | LOD0 | LOD1 | LOD2 |
  |---|---|---|---|
  | `beard_goatee` | 4,027 | 1,185 | 406 |
  | `beard_handlebar_moustache` | 2,308 | 622 | 177 |
  | `beard_boxed_short` | 6,474 | 2,212 | 775 |
  | `beard_boxed` | 7,844 | 2,514 | 702 |
  | `beard_full` | 8,752 | 2,742 | 740 |
  | `beard_spade` | 9,166 | 2,916 | 786 |
  | `beard_forked` | 9,863 | 3,058 | 831 |
  | `beard_braided` | 14,247 | 4,558 | 1,706 |
  | `beard_wild_long` | 15,735 | 4,679 | 1,203 |

- **What the tests hold them to** (`tests/assets/test_beards.gd`, as the game
  wears them; `tests/assets/test_build_hair.gd`, the tool; the old ids and
  wearing one in `tests/test_character_hair.gd`): the moustache covers
  the middle of the upper lip and reaches up to the base of the nose and
  no higher than its tip; no beard lies over the nose; the long wild
  beard hangs well down the chest, and below the neck no beard reaches out
  past the chest; each follows the jaw, chin and mouth sliders, and above
  the mouth it stays on the head as it turns; the long beard lies on the
  breastplate, not under it, standing and walking
  (`tests/assets/test_beards.gd`). On the three
  presets, standing and at two points of the walk, at LOD0 at most 2% of a
  beard's vertices lie more than 3 mm under the skin (measured: 0.1% since
  #230; 0.8%, 1.2% in #205), and at most 2% have a chest piece in front of
  them within 10 cm (measured: 0.8% since #230; 0.6%, 1.1% in #205). Seen from the front is how a beard is held to lie on a piece: the
  hair's measure (a piece within 3 cm out along the skin's normal) counted
  a beard lying on the collar as under it, as the skin under the chin
  faces the collar. With the head turned 45 degrees either way, the jaw
  swings out over the collar and a long beard bends from the chin to the
  chest, which keeps its tip: on the dwarf, whose neck is short, the side
  of the long wild beard dips behind the breastplate's collar a little
  (2.7% of it at LOD0, 3.7% at LOD1 and 5.2% at LOD2, limits 4%, 5% and
  6%, since #230; 9.1% at LOD0 in #225, limit 10%; 10% in #205, 8.7% in
  #218), and at most 0.4% of a beard lies in the body at LOD0 and LOD1
  (limit 1%; 1.4% in #225, 2.4% in #205, 0.9% in #218), 1.4% at LOD2
  (limit 2%). Since #225 the braided
  beard's braids' ends follow the chin round at least 0.4 as far as the
  chin (measured: 0.49 on the human, 0.57 on the dwarf; 0.58 and 0.64
  since #230), and on the dwarf
  at most 5% of the edges of a long beard's LOD0 below the neck are
  squashed or stretched by more than 1.4 times against its median
  (measured: 2.6% to 4.9%; 6.9% to 18.7% before).
- **The known defects fixed** (#218), in the tool where they were
  general, in a beard's data where they were its own:
  - *The cheek edge*, a jagged comb of dark strand tips, worst on dark
    hair (tool): the skin cap thins out by distance on the skin
    (`"soft"`), and a clump rooted near the edge starts as thinly as the
    cap there (`hair_scalp.edge_cover()`), until 3 cm along it; in the
    data, the cheek clumps' strands begin over 1 cm, not 2.5 cm, and the
    edge wavers more (`"ragged"` 4).
  - *The sideburns' straight back edge* (tool and data): the `"back"`
    line, the same on the seven beards that have sideburns, and their
    outer cheek guides moved back to it.
  - *The head turned* (tool): the neck bone between the head and the
    chest, and the curls weighted and shaped as one (see "Weights").
  - *The dwarf's tangled long wild beard*: the curls moving as one (tool),
    and less twist, jitter and curl, and a narrower outer cheek (data).
  - *The weak fork, the wide goatee, the braids' gap, the full beard's
    flare at the jaw* (data): the forked beard's prongs part higher and
    spread wider; the goatee's area and clumps are narrower and lie
    closer; the braids start inside the beard mass, which comes down into
    them; the full beard's cheek clumps lie closer to the jaw.
  - *Skin at the mouth corners* (data): the bare mouth band ends 1.5
    degrees nearer the middle and narrows at the corners.
- **The renders**: `tools/render_hair.gd --sheet beards` draws each beard
  on the three presets, from the front, three-quarter and side, with the
  head turned, and from the player camera's distance: bare-chested without hair, and in the iron
  breastplate with a hairstyle (`--hair ID`, the receding long hair by
  default), so hair and beard are seen as one material.

#### The bust cut (retired)

From #43 (2026-12-19) until #221 the hairstyles, and until #205 the beards,
were cut from the AI asset pipeline's hair and beard busts (`queue_01`, hair
made on a bald mannequin bust; see [docs/ASSET_PIPELINE.md](ASSET_PIPELINE.md),
"The hair_01 framing") by `tools/blender/fit_hair.py`, from a list in
`tools/blender/hair_styles.json`, and fitted to the base body. #206 retired
the tool, its list and its tests, and #179's prototypes (the colour cut of
the busts on a blue mannequin, `proto_hair_key.py`, and its comparison
grids, `render_proto_hair.gd`), once every style was procedural and the
owner had approved them (2026-12-21). #228 removed what only the bust cuts
used from the game: the rigid fit on the head bone and the material without
strands (see "One format" above).

Why it was dropped (#179): image-to-3D fuses the hair and the mannequin into
one surface, so the cut left holes, jagged edges and patches of the
mannequin; each style needed hints of its own (a hairline, a moustache's
height, a face the beard covers); the side of the hair the image does not
show is made up, the hair was no longer than the bust, and as a fused shell
a hairstyle could only be rigid on the head, so it stopped at the
shoulders. A procedural style can still be improved, at any length, the
same every time, without a GPU.

The ids of the cut styles still work: each procedural style names the bust
cuts it replaces (`"replaces"`), so a save, an NPC sheet or the creator that
names one gets the new style (`HairStyle.canonical_id`), which does not
read the busts.

The busts themselves stayed after #206, because the owner had tagged all 34
`keep` (#139). On 2026-12-21 the owner let them go: #227 deleted them from
`assets/generated/queue_01/` (their verdicts in `tools/asset_reviews.json`
are now `drop`, applied, with the `keep` before them kept as history), and
the cleanup's support for busts, which only rebuilt them
([Asset lifecycle](#asset-lifecycle): "No mannequin busts any more"). The
test set's beard bust (`test3d_01/beard_full_1`) was not part of that
decision and stays, approved, though nothing uses it any more and the
cleanup can no longer rebuild it as it was made.

## Character progression

**Not built yet.** The character grows by **learning**: there are no levels and
no generic experience points, and a patient character can master everything.
Each field is learned in its own way. Crafters get better by crafting, mages by
reading and by talking to other mages, and fighters by boasting to a warrior
about a move they never did. Learning a spell or a move uses up something the
player gathered for it: insights for magic, deeds for fighting. What is
decided, what is only a direction and what is still open is in
[`PROGRESSION.md`](PROGRESSION.md).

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
  interact, I for the [inventory](#items), B for the
  [recipe book](#crafting), J for the [quest log](#quests), Esc for the [settings](#settings),
  F5 to save. Where there is no settings window (the test scenes), Esc
  releases the cursor and a click captures it again. Every
  input is an action in the project's Input Map; nothing hard-codes a key. The
  movement keys are bound by physical position, so AZERTY gets ZQSD.
- **Interaction:** anything usable (NPCs, crafting benches, doors) carries an
  `Interactable` node, with a verb (`prompt_verb`: "Talk", "Use",
  "Gather", "Take") and a name (`prompt_name`: "Crafting bench"). The player is
  offered the nearest one in front of them within 2 m, shown by the
  [HUD](#ui)'s world prompt ("E  Use" with "Crafting bench" under it), and
  the interact action uses it. What it did is told in a toast
  (`Player.show_message(eyebrow, title, body, kind)`).
- The controller is `scenes/player/player.tscn`; `scenes/debug/player_test.tscn`
  is a test ground with a ramp, steps, a wall and a test workbench.

![Player test scene: walking, climbing steps, camera against the wall, workbench prompt](images/player_test.jpg)

## Art direction

Changed on 2026-12-12 from the flat-shaded low-poly look of the free packs,
which could not fill a whole world in one consistent style and read as too
cartoonish.

- **Painterly stylised realism.** Textures that look hand-painted, stylised
  proportions, a strong palette and atmosphere. The quality bar is a
  well-made MMO of around 2012, but the style is described in our own words
  and copied from no one: no game's or artist's name ever goes into an asset
  prompt.
- **Target hardware: a laptop with a dedicated GPU.** Fidelity goes up from
  the starter set, and the cost is managed with LODs, visibility ranges and
  baked lighting and textures.
- **Migrate one asset at a time.** The KayKit and Kenney assets described
  below stay until something replaces them, so a mixed look is expected for
  a while. There is no big-bang switch.
- Licensing rules are in [`CLAUDE.md`](../CLAUDE.md#asset-licensing);
  attribution goes in [`CREDITS.md`](../CREDITS.md).
- **Free assets** (CC0 preferred, e.g. Quaternius, Poly Haven) only for
  generic things such as rocks, trees and furniture, and only when they fit
  the painterly look.
- **Custom assets** are either modelled by scripts or made by the **AI asset
  pipeline**. Scripted models come from headless Blender, driven by Python
  (see [Tech choices](#tech-choices)), or from Godot
  ([`tools/generate_props.gd`](../tools/generate_props.gd)). The AI asset
  pipeline (#42; its tools are built, its first paid run is the owner's)
  runs:
  1. Claude writes prompt batches (`asset_batches/<batch>.json`): one fixed
     style block, neutral flat lighting, a plain background and fixed
     framing (characters in an A-pose, weapons lying flat in side view,
     clothing worn by an invisible man), from
     `tools/asset_pipeline/styles.json`. What the first GPU session taught
     (2026-12-14, #90; details in
     [`ASSET_PIPELINE.md`](ASSET_PIPELINE.md#style-blocks)):
     - **The style block is `painterly_v5`**, the best of five versions
       tried on 36 assets: believable, lightly stylised proportions, soft
       visible brush strokes, a rich warm palette, a high-fantasy world
       with a light touch of early industrial invention. `painterly_v1`
       read as a mobile-game cartoon and is kept only for old batches, as
       is `painterly_v3`, which the test sets were made with (#139).
     - **A style block never names a concrete thing**, not even as an
       example or exception: the model puts it into every asset (named
       iron and brass ended up on a boulder and a tree). Materials and
       accents go in each asset's prompt; the scripts warn when a style
       block names one from a short list.
     - **Condition is not a style**: a weathered style block barely
       changed the images, so condition is per instance in the material
       (#89, below), and there are no weathered style blocks.
     - **The single-object framings ask for "exactly one"** object, as
       "a single" sometimes gave two, and for "no ground, grass or base
       under it" (untested yet; v5 still put grass tufts under mushrooms
       and a pine).
     - **Clothing (kind `gear`) is framed as worn by an invisible man**
       (`gear_ghost_3q`): a broad-shouldered male torso's shape, with no
       body, mannequin or stand visible. As a prop or on a dress form it
       failed (the model draws dress forms as female, and the form swallows
       or tints the garment); a dark male mannequin grew arms and hid steel
       armour. Partial armour must say what it leaves out, or it grows
       into a full suit.
     - **Hair and beards keep their mannequin-bust framing**: busts and
       beards looked good. (Since #179 hair is made procedurally, without
       the pipeline; see [Hair and beards](#hair-and-beards). Since #227
       the cleanup no longer supports the busts, and since #232 the kinds
       and the framing are retired: see "No mannequin busts any more"
       under [Asset lifecycle](#asset-lifecycle).)
  2. Text-to-image (Z-Image Turbo) runs on a rented GPU (vast.ai), in one
     batched session. Claude may rent it unattended (#86), **only within a
     budget and a maximum duration the owner approved for that session**,
     through `tools/asset_pipeline/vast_session.py`, whose guard rails are:
     a price cap from the budget, machine checks before setup (the GPU
     rented, VRAM, `nvcc`, free disk, a memory integrity check; a failed
     machine is destroyed and the next tried, at most three), a dead-man
     switch on the instance that destroys it at the deadline whatever
     happens on the owner's side, destroy on every exit, and a modest
     prepaid credit with automatic billing off as the final cap. The API
     key (a restricted one) stays on the owner's machine.
  3. Claude culls the bad images in the session, following written
     criteria, and logs why each was kept or dropped (until 2026-12-15 the
     owner did it, from a contact sheet; see
     [Queue and triage](#queue-and-triage)).
  4. Image-to-3D (Pixal3D) turns the rest into models.
  5. Creatures are rigged (UniRig; **planned**, a later issue).
  6. Headless Blender cleans up (`tools/blender/cleanup_generated.py`, one
     process per model): turns the model upright and to face the front,
     drops a cast shadow that became flat plates at its base (#143) or a
     thin skirt of the shadow's grey fused to its foot (#144),
     scales it and sets its origin, squares up furniture and containers,
     rounds up vessels, remeshes it into a clean shell,
     simplifies it to an error tolerance under a triangle ceiling per kind,
     makes LODs, and bakes an albedo, a normal map of its broad forms and a
     condition mask, into `assets/generated/<batch>/`. Trees and other
     foliage are reported, not cleaned up (see
     [Asset lifecycle](#asset-lifecycle)).
  7. The owner triages the cleaned models in a Godot triage app; see
     [Queue and triage](#queue-and-triage).

  The runbook, the batch format and the scripts are in
  [`ASSET_PIPELINE.md`](ASSET_PIPELINE.md); the models' licences are in
  [AI pipeline licences](#ai-pipeline-licences). Raw outputs stay out of
  git, in `$RPG_ASSET_DATA` (recommended `~/rpg-asset-data/`, outside the
  checkout, because the kept images can't be made again; `asset_runs/` in
  the repo when it is not set); raw models are kept Draco-compressed, and
  only the compressed ones are fetched from the GPU instance (#87). Only
  cleaned assets are committed, with one [`CREDITS.md`](../CREDITS.md) row
  per batch.
- **Characters** are built on one parametric base body; see
  [Player character](#player-character) and [Gear](#gear).
- **Painterly character materials** (#35): the base body is painted by a
  stylised texture plus a Godot shader, not by photo skin.
  - **Texture**: `build_base_body.py` takes the mean of MPFB's young
    light-skinned male and female skin textures, so it is neither, and runs a
    Kuwahara filter over it twice (flat strokes of even colour that keep the
    edges), takes the local contrast down to 75% (the shader does the
    shading) and pulls the brightness into eight soft colour bands with a
    little more saturation. The eyes get the same filter; then their irises
    are made grey (their light and dark kept, their mean brightness at 0.8)
    and an **iris mask** (`eyes_iris_mask.png`) marks them: the irises are
    the saturated part of MakeHuman's eye texture (`IRIS_SATURATION`,
    `IRIS_MASK_RADIUS`, `IRIS_BRIGHTNESS`). The brows and
    lashes keep only their alpha and get one dark colour from the material.
    The knobs are the script's `KUWAHARA_RADIUS`, `CONTRAST`,
    `COLOUR_BANDS`, `BAND_SOFTNESS` and `SATURATION`.
  - **Painted occlusion**: the script casts rays from every body vertex and
    stores the ambient occlusion in the vertex colour; the shader darkens the
    albedo by it (`ao_strength`), so creases read as painted in.
  - **Shader**: `scenes/characters/painterly.gdshader` (and
    `painterly_cutout.gdshader` for the brows and lashes,
    `painterly_eye.gdshader` for the eyes and `painterly_gear.gdshader` for
    gear, all sharing `painterly.gdshaderinc`) replaces the lighting: direct
    light falls off in a few soft bands (`bands`, `band_softness`), wraps a
    little past the terminator (`wrap`), tints the terminator warm as if
    light scattered under the skin (`scatter_color`, `scatter_strength`) and
    adds a soft rim on the lit side (`rim_*`). The bands, wrap, rim and
    painted highlight are the **banded light characters and props share**
    (`scenes/shaders/painterly_light.gdshaderinc`, #85), so the two match;
    the skin scatter, the vertex-colour occlusion and the body zones are the
    characters' alone. Ambient light, shadows and fog come from the
    [shared environment](#palette-and-lighting) as for everything else, so
    it follows the day and night cycle. With SDFGI on, the banded light also
    fills the shade ([Settings](#settings), #251).
  - **Materials**: one `ShaderMaterial` per surface in
    `assets/characters/base_body/` (`body_skin`, `underwear`, `eyes`,
    `eyebrows`, `eyelashes`), which the `.glb`'s import settings put on its
    surfaces. Tune the look there, in the editor, without rebuilding the
    body; the underwear's colour is its `tint`.

  The look test in the village, by day, walking, running, at night, a face
  close-up and next to Marta (then KayKit) for scale, rendered by
  `tests/test_base_body_village.gd` under `xvfb-run`:

  ![Base body look test](images/base_body_look_test.jpg)
- **Painterly prop material** (#85): `scenes/world/painterly_prop.gdshader`
  is for the AI asset pipeline's props (a low-poly mesh with an albedo and a
  normal map baked from the dense raw model): `albedo_texture` times `tint`,
  a `normal_texture` (tangent space, flat when unset) at `normal_strength`,
  and the shared banded light, without the characters' skin scatter (a warm
  glow at the terminator would look wrong on wood or metal), vertex-colour
  occlusion or body zones.
  - **The normal map carries broad forms only**, subtly: plank edges,
    bevels, a barrel's bulge. `normal_strength` defaults to 0.5. With only
    about three light bands, fine normal detail makes the band edges
    zigzag, which reads as noise, not as painted steps; and the generated
    albedo already has its shading painted in, so a strong normal map would
    shade the surface twice. The cleanup (#88) bakes it that way: from the
    scan simplified to 30,000 triangles and shaded smooth.
  - **Condition is per instance, through the material** (#89, decided on
    2026-12-14): one model, and every instance of it anywhere from new to
    battered. A "weathered" style block, tried that day, barely changed the
    images, cost a generation and a cleanup per condition and tied
    condition to the mesh. So generated assets are made in their **normal
    condition**; only damaged *shapes* (a broken leg, a dented helmet) are
    separate assets.
    - The cleanup bakes a **condition mask** beside each `.glb`
      (`<id>_<n>_condition.png`): **R cavities** (ambient occlusion, where
      dirt collects), **G convex edges** (where the finish wears off
      first), **B metal** (Pixal3D's metallic, so only metal rusts). The
      shader reads it as `condition_mask`.
    - `wear` is an **instance uniform**, 0 (new) to 1 (battered), so every
      instance shares one material, like the gear's tints. Set it with
      `PropCondition.set_wear(node, value)`
      (`scripts/world/prop_condition.gd`), which sets it on every mesh of
      the prop. Gameplay (durability, use) will drive it later.
    - As wear rises, the cavities darken with grime, the edges get lighter
      and scuffed, the metal rusts, and the whole surface loses a little
      saturation. Each effect spreads from where its mask is strongest
      (`wear_spread_floor`, `wear_spread_softness`), and the mask is read a
      mip level or two blurrier than the albedo (`mask_blur`), so the wear
      comes in broad strokes and still reads as painted. Colours and
      strengths are uniforms (`grime_*`, `scuff_*`, `rust_*`,
      `wear_desaturation`), tuned by eye.
    - **No mask, no wear**: the mask defaults to transparent and its alpha
      gates every effect, so props without one look as before.
    - Pixal3D's metallic marks only some metal: on the test set's
      iron-bound chest the lock rusts, but the iron bands, painted brown in
      the image, aren't marked metal and only scuff.

    The iron-bound chest of the local test set at wear 0, 0.5 and 1, under
    the same light (`tools/render_cleanup_review.gd --wear`):

    ![Prop wear](images/prop_wear.jpg)
  - The KayKit props keep their own materials; each moves to this shader
    when it is replaced, one asset at a time.

  The look test (#101), on the iron-bound chest of the local test set as
  `tools/blender/cleanup_generated.py` cleans it up: in the prop shader
  with its baked albedo, without its baked normal map, with it at the
  default `normal_strength` (0.5) and at 1.0; in the three-quarter view
  and from the front, under the same light from the front left
  (`tools/render_cleanup_review.gd --normal-strength`). The normal map
  stays on broad forms: it rounds the lid and lifts the bevels of the
  bands and the lock, and evens out a facet of the low-poly mesh across
  the front, with no fine noise, no zigzag in the bands and no second
  shading over the painted-in albedo. At 0.5 it is subtle; at 1.0 the lid
  reads rounder and the band edges harder.

  ![Painterly prop look test](images/painterly_prop_look_test.jpg)
- **Animation**: no Mixamo; its files may not be redistributed (see
  [`CLAUDE.md`](../CLAUDE.md#asset-licensing)). CC0 sources come first: the
  Quaternius Universal Animation Library, and the KayKit clips retargeted to
  the base body's rig. The base body uses the **Universal Animation Library**
  (Standard, the in-place clips, CC0) in
  `assets/quaternius_universal_animation_library/`, imported as an
  animation library. Both it and the base body are retargeted at import
  with a `BoneMap` onto Godot's `SkeletonProfileHumanoid`
  (`assets/characters/bone_maps/`), with the silhouette fix on, so their
  skeletons become `%GeneralSkeleton` with the profile's bone names and the
  clips play on the body. Its clips loop by their `_Loop` name suffix. The
  library has no gesture or "use item" clip, so `gesture` takes the talking
  idle and `use_item` the interact reach; the second Universal Animation
  Library has closer ones (a nod, eating and drinking) if they are wanted.
  The KayKit clips are not used on the base body.
  - **The clips keep their posture on the base body** (#155). The retarget
    carries each bone's turn from its rest over to the other rig, so a
    bone points the same way on both only if their rests do: the
    silhouette fix is what lines the rests up. Both imports set it the
    same way: **threshold 0°** (it lines up every bone of the profile, not
    only those more than 15° off) and a **filter** of `Hips`, `Chest`,
    `UpperChest`, `LeftShoulder`, `RightShoulder`, `LeftFoot` and
    `RightFoot`, which it leaves as modelled.
    With the default 15° it straightened different bones on the two rigs
    (the body's pelvis and lower back, the mannequin's upper chest), and on
    the base body the head stood 0.13 hip heights further ahead of the
    ankles than on the mannequin in every clip, the upper back and neck
    bent 9-13° further forwards. The filtered bones are not the same part
    on the two rigs, so lining them up turns the wrong thing: the pelvis
    bone's origin sits at the hip joints on the body and 5 cm behind them
    on the mannequin, so straightening it swings the spine about different
    points; the body's ribcage is one long bone from mid-back to the neck
    (`UpperChest`, 0.36 hip heights) where the mannequin's is two (0.19),
    and the profile aims `UpperChest` between the neck and the shoulders,
    which sit differently; the mannequin's clavicles run 38° back from a
    sternum 8 cm in front of its neck, the body's straight out from beside
    its neck, so lined up, the clips swung the body's shoulder blades 38°
    back against its ribcage in every clip; and the foot bone runs from
    the ankle to the ball, which sits lower over the sole on the body (a
    flat foot points it 27° down, the mannequin's 31°), so lined up, the
    body's foot tipped onto its toes. The choice was measured, not
    derived: with it, the head stands over the feet as on the mannequin
    (Idle, Walk and Jog within 0.03 hip heights), the limbs and neck point
    within 3°, the upper back (Chest joint to neck) within 5°, and the
    clavicles turn against the ribcage within 5° of the mannequin's
    (`tests/test_retarget_posture.gd` checks all four). The body's
    import also lifts it 1.2 cm (`base_height_adjustment`): with its legs
    lined up, the idle's soles sank 1.7 cm into the ground, and 0.6 cm
    with the lift, about as before. That lift raises the
    body, not its legs, so the ground speeds leave it out. At the walk's
    toe-off the clip points the trailing toes down as on the mannequin,
    whose own toes go 2.6 cm into the ground there; the base body's stay
    out, but bigger feet (the foot size slider) went 3 cm in, so the
    skeleton's `ToeGround` (#159) now runs on every body. (Bigger feet's
    ball went in too as the heel rose, before and after #155; `ToeGround`
    turns the foot up at the ankle for it since #164, and a smaller
    foot's planted foot down since #168.)
  - **The idle is the base body's own** (#109),
    `assets/characters/animations/base_body_idle.res`, built by
    `tools/build_base_body_idle.gd` from the library's idle and loaded as
    the `base_body` library (`CharacterAnimations` plays it as
    `base_body/Idle`). The library's idle is a fighter's stance: feet wide
    and one ahead of the other, knees bent, fists clenched, the right arm
    swung back. Before #155 the retarget made it worse: the base body's
    upper back and neck bent further forwards than the mannequin's (the
    head stood about a quarter of the hip height ahead of the hips, against
    a tenth on the mannequin). Since #155 the body plays it as the
    mannequin does. The rebuilt idle keeps only the clip's motion (its
    breathing, sway and the hips' bob, as each bone's turn from its mean),
    slowed 3.6 times (the clip breathes every 1.25 s, out of breath; the
    idle every 4.5 s, a 9 s loop of two breaths), over a relaxed pose of
    its own: the spine upright over the pelvis as it was modelled, the
    weight on the left leg (that hip up, the shoulders tilted
    back the other way), the shoulders at rest, the arms hanging loosely
    with relaxed hands (each finger curls gently, a little more towards the
    little finger, the thumb a quarter of the fist's way: a hand at rest,
    not a grip), the feet about hip-width apart, side by side and pointing
    straight ahead, planted by two-bone IK, and soft knees. The feet take the clip's pitch,
    counted from the rest's own (the rest points the foot 25° down, as it
    was modelled). Its pitches are measured from the retargeted rest, which
    stands the lower back and the neck straight up (13° and 19° back from
    the model), so they bring those forwards again; #155 re-tuned them to
    keep the stance the idle had. The forearms and hands keep the clip's
    turn in the body's space, so the weapon hold works over it as before.
    The creator, the player and the base-body NPCs all play it. Options for later: video-guided animation with
  Puppeteer (parts of which are non-commercial; see
  [AI pipeline licences](#ai-pipeline-licences)) and text-to-motion models (HY-Motion's licence may exclude the
  EU). Game code keeps naming animations through `CharacterAnimations`, never by clip name.

What is there now:

- **Starter set**: KayKit Adventurers (characters), KayKit Medieval Hexagon
  (buildings, fences, props, trees, rocks) and Kenney Survival Kit (workbench,
  anvil, tools, grass), under `assets/<pack>/` and listed in
  [`CREDITS.md`](../CREDITS.md). The NPCs share the KayKit rig: one
  skeleton with separate head, body, arm and leg meshes. The
  [base body](#player-character) has replaced them for the player and for
  the NPCs of the playable races (#41); Fizzwick, a gnome, still uses one.
  Game code names
  animations through `CharacterAnimations` (`scripts/characters/`), never by
  clip name.
- **Mossbrook props** (`assets/mossbrook_props/`, CC0): the steampunk accents
  (gears in three sizes, straight pipe, elbow, valve, boiler), a goods rack and three
  bushes. None of the free packs had brass gears or pipes, and their bushes
  were textured leaf cards that did not match the flat-shaded starter set, so
  these are modelled in code by
  [`tools/generate_props.gd`](../tools/generate_props.gd), which writes the
  `.glb` files. Change a model there and rebuild only that model rather
  than editing the `.glb`, and never rebuild an approved one unless its
  issue says to (see [Asset lifecycle](#asset-lifecycle)). They are built
  at 1 unit = 1 m, so they import at scale 1.
- **Mossbrook items** (`assets/mossbrook_items/`, CC0): the stock models of
  the base item types and the material shapes, and their icons, made by the
  same generator and by `tools/render_item_icons.gd` (see [Items](#items)).
- **Scale**: 1 unit = 1 m. Characters are used as imported: the KayKit NPCs
  are about 2.3 m to the top of the oversized head, the player's base body
  about 1.8 m. Packs are brought to that scale in their
  `.import` files (`nodes/root_scale`): KayKit Medieval Hexagon ×5, Kenney ×4,
  so scenes place models at scale 1.

### Queue and triage

Decided on 2026-12-15 (#132), with the owner, after PR #131. **All of it
is a work in progress**: the tag vocabulary, the recurrence threshold, the
culling criteria and the estimate's figures are first guesses, expected to
change as sessions teach us more.

Why: one evening of PRs (#101 #102 #111 #112 #125 #126 #129) all started
from looking closely at one crate, and each quirk found there became its
own measure-then-decide issue. That doesn't scale to thousands of models.
So whole batches are reviewed at once, and only **recurring** defects
become pipeline work; a one-off is rerolled.

1. **GPU sessions are separate from issues.** An issue asks for models
   (new ones, or regenerations) by adding requests to a **queue** (#133). A
   session empties the whole queue, and runs only when the owner says "run
   the queue". The owner still approves a budget and a maximum duration for
   each session (see [`CLAUDE.md`](../CLAUDE.md)); the session's estimate
   (3) is what the owner sees before approving them.
2. **Claude culls the images in the session** (#136), following written
   culling criteria in the runbook, and logs every kept and dropped image
   with its reason (`cull.json`; `cull.py` moves the dropped images aside
   rather than deleting them). No session waits on the owner in the
   middle. The owner audits the culling log, from the contact sheet, for
   the first few sessions (the runbook starts at three; the owner ends the
   audit when satisfied).
3. **One estimate** (#134) of the time and cost to empty the queue. The time
   is how long the owner's **laptop must stay on**: setup, images,
   image-to-3D, fetching and the local Blender cleanup. Time matters more to
   the owner than cost. The real times are recorded after each session, to
   correct the figures.
4. **The owner triages the cleaned models** in a Godot triage app (#135),
   with a fixed vocabulary of tags, each mapped to an action, plus a
   free-text note:

   | Tag | Action |
   | --- | --- |
   | `keep` | The asset becomes `approved`. |
   | `reroll` | Same prompt, new seed; queued. |
   | `reprompt` | Claude rewrites the prompt before the next session (a note is required); queued. |
   | `cleanup:<defect>` (`leans`, `oval`, `holes`, `streaks`, `smear`, `fragments`, …) | Tallied across batches; becomes a pipeline issue only once it recurs past a threshold. Until then the asset is rerolled. |
   | `drop` | Not needed; removed. |

   The verdicts are committed build-time data (#133). When the owner marks
   a problem as already visible in the source image, that feeds the culling
   criteria (2). A `keep` or `drop` on a model (typically one that replaces an
   earlier `reroll` or `cleanup:` verdict) withdraws the request that makes
   that asset again, if it is still waiting (not yet taken by a session):
   `apply-reviews` does it on its own and says which request it withdrew,
   so a reroll the owner no longer wants costs no GPU time. There is no separate withdraw command (owner's
   decision, 2026-12-18, #148).
5. **The app triages; it does not run sessions.** Claude runs
   `vast_session.py` and the batch scripts within the approved budget, as
   before.

The owner's `keep` is what approves an AI pipeline asset; see
[Asset lifecycle](#asset-lifecycle). That holds for test output too
(decided 2026-12-15, #139): a test set's models the owner keeps are
committed as game assets, not thrown away. Their batch is committed as it
was made, and a style block it names stays in `styles.json`, kept only for
old batches, so the provenance stays true; a reroll of a test asset uses
the current default style block. The procedures are in
[`ASSET_PIPELINE.md`](ASSET_PIPELINE.md#queue-and-triage), as the issues
above build them.

### AI pipeline licences

Read on 2026-12-13 for #42, from the LICENSE and NOTICE files and the
Hugging Face model cards themselves, not the repo badges. The commit or
model revision read is given for each. This is a record of what the files
say, not legal advice.

**Findings.** No licence the pipeline uses restricts a territory (the EU
included), forbids commercial use, or claims what the models make: Z-Image
Turbo is Apache-2.0 and Pixal3D MIT. But Pixal3D's default setup also
downloads two models whose weights are **non-commercial**: RMBG-2.0,
which its NOTICE does not mention, and MoGe-2, whose MIT code it lists but
not its weights' licence. And Puppeteer's rigging is **non-commercial research
and education only**. So (decided in #42):

- the pipeline **never loads RMBG-2.0 or MoGe-2**: `images_to_3d.py` gives
  Pixal3D the MIT BiRefNet weights for background removal (the default of
  Pixal3D's own BiRefNet loader) and the framing preset's field of view
  (Pixal3D's `--fov` path), and `setup_instance.sh` never fetches them;
- creatures will be rigged with **UniRig**, not Puppeteer;
- what the pipeline makes is the project's, and is committed as **CC0**,
  like the other generated assets, with one `CREDITS.md` row per batch.

The files:

- **Z-Image Turbo** (text to image). Code: `Tongyi-MAI/Z-Image` `LICENSE`
  (26f23ed), **Apache-2.0**, with no NOTICE file. Weights:
  `Tongyi-MAI/Z-Image-Turbo` (f332072), model card `license: apache-2.0`;
  the repo has no separate licence file. The weights bundle a Qwen3 text
  encoder and a VAE whose config names `flux-dev`; Black Forest Labs'
  `flux` README states that the FLUX.1 autoencoder weights are released
  under Apache-2.0. No territory, commercial-use or output clause.
- **Pixal3D** (image to 3D). Code: `TencentARC/Pixal3D` (f7cf384) `LICENSE`,
  **MIT** (© 2026 Tencent), and `NOTICE`, which adds a non-binding
  "Responsible Use" note (no non-consensual sexual content, content
  involving minors, impersonation and the like) and lists third-party
  components: TRELLIS.2, Direct3D-S2 and MoGe (MIT) and "dinov2"
  (Apache-2.0). Weights: `TencentARC/Pixal3D` (b0cb2e1), the same MIT
  `LICENSE` and a `NOTICE` without the Responsible Use note.
  - **The EU block is gone.** The repo's first `LICENSE` (d42dcaa,
    2026-05-12) allowed academic use only and said Pixal3D "IS NOT INTENDED
    FOR USE WITHIN THE EUROPEAN UNION". Commit 5098ba1 (2026-05-20,
    "update LICENSE") replaced it with MIT.
  - **TRELLIS.2** (`microsoft/TRELLIS.2`, 75fbf01): MIT. Pixal3D's `main`
    branch is built on its code. **Direct3D-S2** (`DreamTechAI/Direct3D-S2`,
    a1cf235, `LICENSE.txt`): MIT; only Pixal3D's `paper` branch uses it.
  - **The NOTICE does not cover every model Pixal3D downloads.** Its
    `pipeline.json` and `inference.py` also load:
    - **DINOv3** (`facebook/dinov3-vitl16-pretrain-lvd1689m`, ea8dc28,
      gated; `inference.py` uses the ungated mirror
      `camenduru/dinov3-vitl16-pretrain-lvd1689m`), under Meta's **DINOv3
      License** (`LICENSE.md`, 2025-08-19), not Apache-2.0. Worldwide; for
      users in the EEA the licensor is Meta Platforms Ireland. It allows
      use, modification and redistribution, commercial use included, makes
      the user the owner of derivatives they make, and claims nothing over
      outputs. It forbids uses that break trade controls or relate to
      "military or warfare purposes … or the development or use of guns or
      illegal weapons", and is governed by Californian law. The
      "dinov2" line in the NOTICE is MoGe's vendored DINOv2 code.
    - **RMBG-2.0** (`briaai/RMBG-2.0`, 6a88d6a, gated), the background
      remover named in `pipeline.json`: the Bria RMBG-2.0 licence, linked to
      **CC BY-NC 4.0**; the gate form says the weights are "open source for
      non commercial use only" and asks the user to acknowledge
      "non commercial use to be Personal use / Academy / Non profit".
      Pixal3D loads it whenever the pipeline is created, and runs it on any
      input image without a real alpha channel. The original BiRefNet
      weights (`ZhengPeng7/BiRefNet`, e2bf8e4) that the same loader
      defaults to are **MIT**.
    - **MoGe-2** (`Ruicheng/moge-2-vitl`, now `microsoft/moge-2-vitl`,
      5d29d9b): code MIT, weights **CC BY-NC-SA 4.0**, "for non-commercial
      use only" (MoGe README). `inference.py` uses it to estimate the camera
      field of view, unless `--fov` is given.
    - **NAF** (`valeoai/NAF`, 37f2dfc, fetched through `torch.hub`):
      Apache-2.0.
- **UniRig** (rigging). Code: `VAST-AI-Research/UniRig` (6793c66)
  `LICENSE`, **MIT** (© 2025 VAST-AI-Research), but it vendors Michelangelo
  code under **GPL-3.0** (`src/model/michelangelo/LICENSE`). Weights:
  `VAST-AI/UniRig` (36842e2), model card `license: mit`. GPL-3.0 binds
  redistributing the tool, which this project does not do; it does not
  cover the rigs the tool outputs.
- **Puppeteer** (rigging and video-guided animation). Code:
  `Seed3D/Puppeteer` (1c0f9fc) `LICENSE`, **Apache-2.0**. Weights:
  `Seed3D/Puppeteer` (d83b1b7), model card `license: apache-2.0`. Its
  submodules are not Apache-2.0:
  - **PartField** (skinning; NVIDIA License): "The Work and any derivative
    works thereof only may be used or intended for use non-commercially …
    for non-commercial research and educational purposes only";
  - **Michelangelo** (skeleton): GPL-3.0;
  - **CoTracker** (animation): CC BY-NC 4.0;
  - **Video Depth Anything** (animation): the small model Apache-2.0, the
    large one CC BY-NC 4.0;
  - ptlflow: Apache-2.0.

  So Puppeteer's rigging, which needs PartField, is limited to
  non-commercial research and education, a narrower grant than
  "personal use", and the pipeline does not use Puppeteer. Its
  video-guided animation (see Animation, above) would need CoTracker, also
  non-commercial.

### Palette and lighting

This is the look of the village as it is now, with the starter set. The
shared look lives in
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
- **Richer techniques** (global illumination, ambient occlusion, volumetric
  fog, glow…) are off by default; the player turns them on in the
  [settings](#settings). Their look is set in the same environment.
- No toon or outline shader for now.

[`scenes/debug/asset_showcase.tscn`](../scenes/debug/asset_showcase.tscn) lays
out every imported model under this environment:

![Asset showcase](images/asset_showcase.jpg)

The Mossbrook props up close, and placed around Fizzwick's workshop in the
village:

![Mossbrook props](images/asset_showcase_props.jpg)

![Fizzwick's workshop](images/village_workshop.jpg)

## Asset lifecycle

Decided on 2026-12-13 (#72): **an asset we're satisfied with is approved,
and an approved asset is never recreated.** Only an asset we're not
satisfied with is rebuilt. The world is meant to be big enough to explore
for days or weeks, which means thousands of models; a script that rebuilds
everything it owns gets slower with every model, and every change to it
risks moving assets nobody meant to change. Freezing approved assets makes
the committed file the source of truth; the script stays as the record of
how the asset was made.

- **Who approves: Claude.** When the worker that builds an asset is
  satisfied with it, after checking its renders by eye, the asset is
  approved in the same commit. The owner does not approve assets by hand.
  The owner reports problems seen in game; each report becomes an issue that
  puts the named asset back to `draft` and rebuilds it. This still holds for
  script-built assets (props, gear, icons, portraits).
- **Who approves an AI pipeline asset: the owner**, changed on 2026-12-15
  (#132). The owner's `keep` in the triage app approves it (see
  [Queue and triage](#queue-and-triage)). Triage puts every cleaned model
  in front of the owner anyway, and each tag already decides what happens
  to the model next; `keep` is the one that ends its review.
- **What is frozen**: an approved asset's authored content, its shape and
  its paint. Derived steps may still rerun from the approved asset when what
  they depend on changes: fitting a gear piece to the base body (its shape
  keys and skin), item icons and NPC portraits. Rebuilding the base body
  itself is a change to an approved asset (a new issue, with a reason), and
  refitting every approved gear piece from its stored mesh is the expected
  consequence.
- **The manifest**, [`tools/asset_manifest.json`](../tools/asset_manifest.json),
  lists every generated file (path, as `res://`) with the tool that made it
  and its status, `draft` or `approved`; an entry may carry a `note`. An
  AI pipeline asset's entries also carry its **provenance** (#88), so it can
  be made again: its `batch`, the asset's `id` in it, the kept `variant`
  and the `image_sha256` of the source image (the kept images are the one
  part of the pipeline that can't be made again). Its
  `hand_made` list names the hand-written files that share the generated
  directories (licence files, the `ShaderMaterial`s). Hand-made and
  third-party assets elsewhere (MPFB, KayKit, Kenney, Quaternius, fonts) are
  out of its scope, and so are the UI theme files `tools/build_ui_theme.gd`
  writes from the tokens (see [UI](#ui)). `tests/assets/test_asset_manifest.gd`
  fails when a file in a generated-asset directory (`assets/gear/`, `assets/mossbrook_props/`,
  `assets/mossbrook_items/`, `assets/mossbrook_portraits/`,
  `assets/characters/base_body/`) is not listed, or when the manifest names a
  file that doesn't exist; `.import` files are ignored.
- **At the start** every generated asset was marked `approved`, except the
  amulet (`assets/mossbrook_items/amulet.glb`, its icon and its mask), which
  had a known defect (#71) and was `draft`: its gem and setting had
  overlapping bottom caps. The gem now starts just above the setting's
  bottom; the model was rebuilt on its own (the icon and mask came out
  unchanged, the fault being on the underside) and all three were approved.
- **The tools enforce it** (#73). Every asset tool (`tools/generate_props.gd`,
  `tools/render_item_icons.gd`, `tools/render_npc_portraits.gd`,
  `tools/blender/build_placeholder_gear.py`, `tools/blender/fit_gear.py`,
  `tools/blender/build_hair.py`, `tools/blender/build_base_body.py`) owns
  assets, each named by an id
  (a model's, icon's, gear piece's or hairstyle's file name, an NPC's id,
  `base_body`)
  and made of the files it writes. The rules are in
  [`tools/asset_manifest.gd`](../tools/asset_manifest.gd), which the unit
  tests cover, and its Python twin `tools/blender/asset_manifest.py`:
  - `--only ID` (repeatable) builds the assets named and writes nothing
    else; `--all` builds every asset the tool owns. With neither, a run
    builds only the assets with a file that is missing, not in the
    manifest, or `draft`, and says which; when nothing is, it writes
    nothing.
  - A run that would overwrite an `approved` file without `--force` writes
    nothing, names the asset and exits non-zero. `--force` is for an issue
    that rebuilds an asset, and for rerunning a derived step on approved
    assets (refitting the gear, re-rendering icons or portraits) when what
    they depend on changed.
  - A run lists each file it wrote that the manifest doesn't know as
    `draft`. **Approving is a manual edit** of the manifest (`draft` to
    `approved`), made after checking the renders by eye; no tool changes
    a status, not even `--force`.
  - The Blender scripts' `--out DIR` outside the repo (a scratch build)
    doesn't read the manifest: it builds every asset named, or all of them.
  - Each tool's commands are in its header; for example, the amulet's
    model and icon:

    ```sh
    godot --headless -s tools/generate_props.gd -- --only amulet
    xvfb-run -a godot --path . -s tools/render_item_icons.gd -- --only amulet
    godot --headless --import
    ```

- **Derived files have their own entries.** A gear piece's modelled mesh
  (`src/<id>.glb`, `src/<id>.json`) and textures are made by
  `build_placeholder_gear.py` (or `fit_gear.py --mesh`); its fitted
  `<id>.glb` and `<id>.json` by `fit_gear.py`. Icons and portraits are
  their tools' own entries. So the tools can rerun a derived
  step on its own, guarded by its own status.
- **Migrating the gear** (#73): the approved pieces' modelled meshes were
  made once by `build_placeholder_gear.py --all --force`, which wrote their
  textures and sidecars byte for byte as before. Their fitted meshes, now
  fitted from the stored `src/` mesh, differ only in normals rounded by the
  round trip through a `.glb` (by at most 0.01; shapes, weights and
  positions are the same), and the gear icons and the portraits of the
  NPCs who wear gear were re-rendered from them (a few pixels at edges).
- **Byte-identical rebuilds** (#59, #66) are now only a convenience while
  iterating on one asset, so that rebuilding it shows only the change you
  made. They are not a requirement: an approved asset is not rebuilt, so
  nothing depends on a rerun reproducing it.
- **Approved assets are simply assets** (decided on 2026-12-21, #237): they
  are not tested on every run. The tests of every asset tool (the Blender
  scripts, the AI pipeline and its cleanup, the `tools/*.gd` generators and
  renderers, the triage app and the showcases) and every test that measures
  or rebuilds the assets they made are the **asset tests**, in
  `tests/assets/`. They leave the normal gate 2 and CI runs, and run only
  when asked for (`tools/run_tests.py --assets`, or by hand in CI) or when a
  change touches an asset tool or its outputs: the paths
  `tools/run_tests.py --asset-paths` prints, for which CI runs them by
  itself. **A worker on an asset issue runs them** (building, rebuilding or
  approving an asset, or changing a tool, its data or an asset test); see
  [`CLAUDE.md`](../CLAUDE.md#gates). What the game does with assets
  (loading a style, wearing it, hiding it under headgear, the `replaces`
  ids, the sidecar's contract, an NPC's sheet) stays in the game tests,
  kept cheap: one or two assets, not every one on every preset. An approved
  file is protected by the tools, which refuse to overwrite it without
  `--force`, not by a test that rebuilds it.

**Budgets of the AI pipeline's assets** (#88). A cleaned-up model gets as
few triangles as keep it within an **error tolerance** of the raw scan, not
a fixed number:

- LOD0 is the simplest version of the remeshed scan that stays within the
  kind's `tolerance` of it (0.5% of the model's size for every kind, in
  `tools/asset_pipeline/kinds.json`; the 99th percentile of the distance,
  both ways). The kind's `triangles` is only a **ceiling** (props 4,000,
  weapons 3,000, gear 8,000, hair 12,000), which a batch entry can change
  (`triangles`); a model that needs more stays at its ceiling and the
  cleanup says how far off it is. So simple things come out small: on the
  first test set the longsword is 156 triangles and the iron-bound chest
  840, where the old fixed budget gave every prop 4,000.
- LOD1 and LOD2 are a half and a quarter of LOD0, sharing its texture,
  but never past a looser tolerance (4× and 8× LOD0's), so they never break
  up. When a model's tiny tunnels (gaps between planks) stop LOD0's
  simplification short of that, the LOD is made from a coarser remesh
  whose tunnels have closed, with LOD0's UVs carried over onto it: every
  LOD still shares LOD0's one texture and condition mask (#93).
- The textures are an albedo and a **normal map of broad forms only**,
  baked from the scan simplified to 30,000 triangles, so the banded light
  of the [prop shader](#art-direction) doesn't zigzag; and a **condition
  mask** beside the `.glb`, for per-instance wear (#89): R the cavities, G
  the convex edges, B the metal. Each bake fills the whole texture, so
  the LODs' faces that span the gaps between LOD0's UV islands never show
  them as dark slits (#146).
- **Each texture is stored once, as a PNG beside the `.glb`** (#147,
  decided on 2026-12-17). A cleaned model is four files:
  `<id>_<n>.glb`, `<id>_<n>_albedo.png`, `<id>_<n>_normal.png` and
  `<id>_<n>_condition.png`. The `.glb`'s material references the albedo
  and the normal map by URI instead of embedding them, so Godot imports
  them as ordinary textures (as it does every other texture, its defaults
  with `detect_3d`) and extracts nothing on import. The cleanup knows all
  four names up front and lists them in the manifest as drafts with the
  model's provenance, so triage approves or drops them together, with no
  hand edit. The alternatives were to keep Godot's extraction and list the
  extracted copies (every texture stored twice, about 1.6 MB a model) or
  to import the embedded images as they are (uncompressed or Basis
  Universal, and not hand-editable). The 25 test-set models committed
  before (#139) were cleaned again in this layout; their extracted
  duplicates stay only in git history.
- **Trees and foliage are out of scope.** Leaves, needles and twigs break
  up into fragments when the scan is remeshed, and a solid low-poly mesh
  can't stand for them; the cleanup reports such a model as needing a
  foliage approach and goes on. Trees and bushes are procedural instead,
  and the pipeline makes only their textures (see
  [Trees and foliage](#trees-and-foliage)). **Thin gear is not foliage**
  (#141): a hollow garment's cloth, a strap or a lens is a sheet thinner
  than a voxel of the shell, which breaks up as leaves do at the shell's
  resolution but holds at twice it, where leaves still break off; such a
  model is cleaned up.

- **Furniture and containers are squared up** (#102). Pixal3D builds a
  model from one perspective image, and a boxy one can come out with walls
  that lean a degree or three (the test set's crate narrowed towards the
  top, two of its walls 2.3° and 2.7° in), which reads as badly made in a
  world of straight buildings. The cleanup itself keeps the lean, within
  its tolerance. So the kinds `furniture` and `container` (props in every
  other way; `square_up` in `kinds.json`) have their solid walls made
  upright and parallel and their top level, by moving every vertex in
  proportion to its height, before the model is remeshed. Splayed legs,
  round and organic things are left alone: a barrel has no clear walls, a
  table's legs aren't solid walls, and a rock or a creature is never of
  those kinds.

- **Vessels are rounded up** (#126). Pixal3D sometimes squashes a round
  model along the line of sight of the camera that took the image: the
  test set's barrel came out 1.19 : 1 from above (0.82 m wide, 0.69 m
  deep), while its bottle, lantern and mushrooms are round to within a few
  percent (#112). An oval barrel next to round ones reads as wrong, and
  making it again costs a GPU session and may come out oval again. So the
  kind `vessel` (barrels, bottles, jars, pots, buckets, columns; a prop in
  every other way; `round_up` in `kinds.json`) has its horizontal slices
  fitted with ellipses and, when the slices that fit span its main body
  and are oval the same way, each stretched along the short axis until it
  is round, before the model is remeshed. The stretch follows the height
  (the barrel's rim was rounder than its staves), and lengthens the depth
  Pixal3D guessed rather than shortening the width the camera saw. A
  vessel whose main body isn't round in plan (a lantern's frame) is left
  alone; something oval on purpose (an oval tub) is a `prop`.

- **Ghost garments stand as worn** (#145). A model whose origin is at its
  base is stood on the flat face under it (a chest's bottom, a vase's foot),
  which also corrects Pixal3D's tilt (the test set's barrel came out 24°
  off where the framing asks 15°). A garment is made as if worn by an
  invisible man, and its hem is no base: where it isn't level (a vest's
  V-front points hang lower than its back) it tilted the vest 23°. So the
  kind `gear` (`ghost` in `kinds.json`) is never stood on its hem: only
  the framing's pitch (0°) is undone, and the invisible body, which Pixal3D
  builds upright, holds it upright.
- **No mannequin busts any more** (#227). From #96 and #163 until #227 the
  cleanup treated the kinds `hair` and `beard` (`"bust"` in `kinds.json`)
  as busts: never stood on the slanted cut across the chest, where the
  image ends the bust (a quarter of the first queue's busts leaned 14° to
  37° on it), and turned to the front by a mannequin bust (points taken
  from a raw bust with a short, symmetric style), since the hair on one
  needn't be symmetric. The game's hair is procedural since #179, and once the owner
  let the busts of `queue_01` go, nothing was left for that support to
  rebuild, so it went with them. The kinds `hair` and `beard` and their
  framing `hair_on_mannequin_3q` stay, only because the batches, the
  queue's taken requests and the recorded sessions that used them must
  stay valid (`test3d_01` among them, with six other kept assets and the
  kept `beard_full_1`). Since #232 (owner's decision, 2026-12-21) they are
  **retired** (`"retired": true` in `kinds.json` and `styles.json`): a
  batch that is only read may name them, but `generate_images.py` refuses
  a batch that does, and `asset_queue.py` a new or waiting request, so no
  new bust is made. The two beard-bust reprompts still waiting
  (`beard_mutton_chops`, `beard_chin_strap`, from #153) were withdrawn;
  a beard style wanted again is made procedurally. See
  [`ASSET_PIPELINE.md`](ASSET_PIPELINE.md#retired-kinds-and-framings).

The steps, numbers and the test set's results are in
[`ASSET_PIPELINE.md`](ASSET_PIPELINE.md#the-cleanup).

**Variation at scale** comes from a few scripts that make many assets, not
from one script per model:

- **Parametric families**: one script with many seeds (or parameter sets),
  each result approved on its own and listed in the manifest as its own
  asset.
- **Modular kits**: parts that snap together (walls, roofs, pipes, fences)
  into many buildings and props.
- **Tints**: one model in many colours, as the items' tint and the gear
  pieces' three channels already do.

## Trees and foliage

Decided on 2026-12-15 (#92): **trees and bushes are procedural.** The AI
pipeline can't reconstruct them (#88): a scanned oak came out in 797
pieces with about 39,000 non-manifold edges, and its leaves broke into
fragments however it was remeshed. So a tree is built from data instead: a
trunk and branch mesh, with **leaf cards** (quads textured with a clump of
leaves) along the last branches.

- **The tool**: [Cosmo Tree Gen](https://github.com/FrogCosmonaut/cosmo_tree_gen)
  (MIT), vendored in `addons/cosmo_tree_gen/` at **v1.1.1** (commit
  `33d6dc8`). [`tools/generate_trees.gd`](../tools/generate_trees.gd)
  builds one **species** per data file, `data/trees/<id>.json`, into
  `assets/trees/<id>.scn`: the generator's trunk, branch-level and foliage
  parameters by name (its `CosmoTrunkParams`, `CosmoBranchLevel` and
  `CosmoFoliageParams`), a seed, the two materials, and optionally a
  trunk collider. Each tree gets three LODs (`_LOD0` to `_LOD2`) that swap
  at 50 and 100 m. Each species is an asset in the manifest, built and
  approved like any other (see [Asset lifecycle](#asset-lifecycle)).
  Variations of a species are more files (or seeds), a parametric family.
- **Bark brightness varies from tree to tree** (#201, decided on
  2026-12-20): a species' optional `bark_brightness`, `[darkest,
  brightest]`, is the range of a factor on its bark texture's colour; the
  oak has `[0.45, 1.0]`, so its trees go from the texture's own pale bark
  to clearly darker. Without it, all trees of the species are alike. Each
  placed tree's value follows from its x and z in the world
  (`ProceduralTree.brightness_at()`, `scripts/world/procedural_tree.gd`),
  so it is the same after every load and in every LOD. All trees still
  share one bark material: the prop shader takes the value per instance,
  from the MultiMesh custom data that `Scatter` sets for each copy, or,
  for a tree placed by itself, from the instance uniform `brightness` that
  the tree's root (a `ProceduralTree`) sets on its LOD meshes. The tool
  stores the range in the tree's scene, so rebuild the species after
  changing it. The leaves don't vary.
- **The AI pipeline makes only the textures** for trees: a tiling bark and
  RGBA leaf-cluster images (the stem at the bottom centre), which image
  models do well (#99). Two asset kinds make a texture instead of a model:
  `bark` (made seamless by blending the image with itself turned half a
  tile round) and `leaf_cluster` (its background removed with BiRefNet,
  then trimmed with the stem on the bottom edge). They go into
  `assets/generated/<batch>/` like the pipeline's models; see
  [`ASSET_PIPELINE.md`](ASSET_PIPELINE.md#tree-textures). The oak has
  pipeline-made textures since 2026-12-20 (`trees_01`). Until a species'
  materials point at such textures, as the berry bush's don't yet, it uses
  stand-ins painted in code by
  [`tools/generate_tree_textures.gd`](../tools/generate_tree_textures.gd)
  (`assets/trees/textures/`).
- **The look**: the bark is in the [prop shader](#art-direction)
  (`scenes/world/painterly_prop.gdshader`); the leaf cards are in
  `scenes/world/painterly_foliage.gdshader`, the same banded light as
  characters and props, with alpha cut-out (`alpha_cutoff`), the
  generator's **canopy normals** (each card's normal bent towards a
  rounded shape round the whole crown, `leaf_canopy_normals`, so the light
  bands run across the crown, not card by card), its inner-crown darkening
  (`leaf_inner_ao`, painted in by `inner_shade`), a little back light, and
  Cosmo Tree Gen's **wind sway** (the card's tip sways more than its stem,
  in a phase from its world position). The materials are hand-made,
  in `assets/trees/`: `oak_bark.tres` and `oak_leaves.tres` with the
  pipeline's textures, and `bark.tres`, `leaves.tres` and
  `berry_leaves.tres` with the stand-ins.
- **Bushes** are the same tool: a species without a trunk
  (`create_trunk: false`), one level of short stems from the ground, densely
  covered in cards. The sample `berry_bush` is #88's berry bush, with
  berries painted into its leaf clumps.
- **Hero trees**: a special tree that must look unique (a village's great
  oak, a dead tree in a story) can still be a **separate, hand-directed
  asset** outside the procedural tool. The tool is for the many trees of
  the world, not for every tree.

What the spike found, on Godot 4.8 (the addon was made on 4.6.2):

1. **Scripted and headless: yes, for building.** `CosmoTreeGen.new()`,
   `apply_preset()` and `generate()` run under `godot --headless -s`, a
   tree in about 30 ms (the oak: 6,338 / 2,530 / 954 triangles). The
   addon imports and parses cleanly on 4.8. Its own export,
   `export_gltf()`, runs only in the editor (it returns
   `ERR_UNAVAILABLE` outside, because it waits for the editor's import to
   write the LOD ranges and the external materials into the `.import`
   file), and a `.glb` can't keep shader materials anyway. So the tool
   saves a **Godot scene** (`.scn`) with the meshes in it and the
   materials linked; it needs no import step. Its bytes differ from build
   to build (Godot gives a saved scene's nodes random ids), but the same
   species always makes the same meshes. The addon's **impostor** (a
   billboard as the last LOD) needs a renderer to bake and is not used:
   LOD2 stays in view at any distance. The editor plugin is not enabled;
   the tool doesn't need it.
2. **Our own textures: yes.** The generator reads `albedo_texture` from
   whatever material it is given, a `ShaderMaterial` included: the bark's
   width and the species' `texel_density` set the bark's UV scale, and
   the leaf texture's aspect sets the cards' shape. The generator maps the
   bark by the distance round the trunk, so the grain slanted where the
   trunk widens and met in a V on the far side (#197). The tool therefore
   gives each trunk, branch and root a whole number of repeats round it,
   the same at every height, and leaves the addon unchanged: the grain
   follows the trunk, and the bark stretches a little at the flare and
   narrows towards the tips. The tool also **tapers the joins**: the
   generator starts a branch as a blunt tube inside its parent, so a thick
   one left the trunk like a sawn-off beam (#198). The underside of every
   branch that leans along its parent now starts two of its radii further
   down, in a point just under the parent's bark, in every LOD and for any
   species. Both our shaders name
   their albedo `albedo_texture`. The leaf textures are imported with
   mipmaps that keep their alpha-test coverage, so distant cards don't
   thin out.
3. **The painterly look: acceptable.** The crown reads as one soft mass in
   a few light bands, lighter on the sun's side, with the inner crown
   darker. Seen edge-on, some cards show as thin streaks, most in the
   bush. **Wind works when scattered**: `Scatter` draws trees as
   `MultiMeshInstance3D`s, and a MultiMesh instance's transform is part of
   `MODEL_MATRIX`, so each copy sways in its own phase
   (`tests/test_painterly_foliage.gd` renders scattered oaks twice, 0.3 s apart: the
   frames differ with wind and are the same without). Scattered, a tree
   keeps its LODs: each LOD's `MultiMeshInstance3D` gets the LOD's
   visibility range, so only the LOD for the distance is drawn (#98; see
   "Dressing").

The sample oak, side-lit from the left and back-lit from behind, beside the
base body; below, its LOD1 and LOD2
(`tools/render_tree_review.gd --lods`, under `xvfb-run`):

![The sample oak](images/trees_oak.jpg)

A group of oaks under the game's own sun, each with its own bark brightness;
below, the same group without (`tools/render_tree_review.gd --group`):

![Oaks with and without bark variation](images/trees_oak_group.jpg)

The sample berry bush, the same way as the single oak:

![The sample berry bush](images/trees_berry_bush.jpg)

Build, import, and render for review (`--only` names the species):

```sh
godot --headless -s tools/generate_tree_textures.gd -- --only leaves   # stand-in textures
godot --headless --import
godot --headless -s tools/generate_trees.gd -- --only oak
xvfb-run -a godot --path . -s tools/render_tree_review.gd -- --only oak --lods
xvfb-run -a godot --path . -s tools/render_tree_review.gd -- --only oak --group
```

The village's trees and bushes (KayKit, Kenney and the Mossbrook bushes)
stay until species replace them, one asset at a time.

## UI

The interface follows the **Brass & Vellum** design system in
[`design_system/`](../design_system/README.md): cast brass, dark iron, oiled
wood, wells and vellum, lit from above, set in Cinzel and EB Garamond. Its
README holds the principles, colours, type, spacing, shapes, states and
motion; its components are written for HTML and CSS and are the reference
for how each screen should look. The owner chose this "realistic high
fantasy" look for the UI, which the 3D world's move to
[painterly stylised realism](#art-direction) now brings closer.

- **Tokens are the source of truth.** `design_system/tokens.json` is mapped
  into Godot by [`tools/build_ui_theme.gd`](../tools/build_ui_theme.gd)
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
    an optional hint below it (`Caption`): `create_select`, `create_range`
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
  - The Dialogue's parts (see [Conversation](#conversation)): the `Dialogue`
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

  Health, aether and stamina bars, dials, the hotbar, the minimap and the
  pause menu are still to come.

![HUD: the world prompt at Marta, with her nameplate](images/ui_hud_prompt.jpg)

![HUD: an "Item acquired" toast after gathering a glowcap](images/ui_hud_toast.jpg)

- **Scaling**: the UI is laid out at 1920×1080 and stretched uniformly to
  the window (stretch mode `canvas_items`, aspect `expand`), so windows never
  reflow. The window opens at 1280×720. The `rpg/ui/scale` setting (0.8 to
  1.5, default 1.0) multiplies the scale. The `UiSettings` autoload applies
  it at start and whenever settings change. The player sets it, and reduce
  motion, on the Interface tab of the [settings window](#settings).
- **Motion**: `UiMotion` has the standard timings: 100 ms for presses and
  hovers, 240 ms for toggles and toasts, and a 160 ms fade plus 8 px rise
  when a window opens. There's no bounce. With `rpg/ui/reduce_motion` on,
  all motion is instant.
- **No raw values in UI code**: UI scripts and scenes use the theme and
  `UiTokens`, never a colour literal or a colour or font-size override
  (`tests/test_ui_lint.gd`, see [`CLAUDE.md`](../CLAUDE.md#ui)). The lint
  scans every script and scene under `scenes/ui/`, `scripts/ui/`,
  `scenes/debug/` and `scripts/debug/`, plus the few UI files that live
  elsewhere (the player and NPC scenes for the HUD and nameplates, the
  portrait, the rarity colours). Its exceptions are listed with a reason:
  the theme machinery (`UiTokens`, the theme builder, `BvStyleBox`) and the
  debug tools that are not game UI (the 3D asset showcase and player test
  stages, the NPC chat debug tool).

[`scenes/debug/ui_showcase.tscn`](../scenes/debug/ui_showcase.tscn) shows
every type style, button variant and state, the fields, a list, panels,
wells, a tooltip card and the glyphs, all drawn by the theme. It is the
visual check against the HTML previews in `design_system/components/`:

![UI showcase](images/ui_showcase.jpg)

Page Down turns to its second page, every component with example content
(run the scene with `-- --page=components` to start there):

![UI components](images/ui_components.jpg)

## Settings

The player's settings (#214): one window, opened with **Settings** in the
main menu and with **Esc** in the game (until there is a pause menu). It has
two tabs, Graphics and Interface. Controls, audio and gameplay settings come
later.

![The settings window in the village, with the ultra preset](images/ui_settings.jpg)

- **The window** (`SettingsScreen`, `scenes/ui/settings_screen.tscn`) is a
  `BvWindow` with a `BvField` per setting, one column, under section
  headings. A change is applied and saved at once; there is no Apply. In the
  game it stands at the right with no scrim, so the player sees what a
  setting does while changing it, and the game clock is paused, so the light
  stays the same meanwhile. Over the main menu it is modal. "Restore
  defaults" is in the footer.
- **The catalogue** (`SettingsCatalog`, `scripts/settings/`) lists every
  setting: its id, tab, section, label, hint, what it can be and its
  default. The window, the file and the checks follow from it, so a new
  setting is one entry there (with its value in each preset, when presets
  should set it) and the line that applies it.
- **The `GameSettings` autoload** holds the values and saves them in
  `user://settings.json`, never in the repo: only what differs from the
  defaults. A value that is unknown or wrong falls back to its default, and
  a damaged file to all of them. A script run with `godot -s` (the build
  tools and the tests) neither reads nor writes the file: it gets the
  defaults, so a committed render never depends on who made it.
- **`GraphicsApplier` is the one place that applies graphics settings**: to
  the renderer, the window, every `WorldEnvironment`, `Camera3D` environment,
  `DirectionalLight3D` and `VoxelGI`, the main viewport and the `SubViewport`s
  in the group `game_viewport` (the character creator's preview). What enters
  the tree later gets the current settings as it enters. Other viewports
  (icons, portraits) keep their own quality.
- **A setting only turns a technique on or off and picks its quality.** How
  it looks, such as the fog's density or the glow's threshold, is in
  [`world_environment.tscn`](../scenes/env/world_environment.tscn), whose
  techniques are all off.

| Section | Settings |
|---|---|
| Lighting | global illumination (off, SDFGI, or VoxelGI, offered only where the scene has one) and its quality; ambient occlusion (SSAO); indirect light (SSIL); reflections (SSR); contact shadows of the sun; volumetric fog: each off, low, medium, high or ultra; glow, on or off |
| Shadows | shadow quality: the sun's atlas (2048, 4096, 8192, 8192 px), the filter, and how far the sun's shadows reach (0.6, 1, 1.5 and 2 times the scene's 80 m). The near splits stay where they are in metres, so near shadows stay as sharp |
| Quality | render scale (50 to 100%) and what upscales it (bilinear, FSR 1, FSR 2); anti-aliasing (MSAA off, 2×, 4× or 8×) and edge smoothing (off, FXAA or SMAA), see [Anti-aliasing](#anti-aliasing); model detail (the mesh LOD threshold: 2, 1, 0.5 or 0.25 px) |
| Display | window mode (windowed, borderless, fullscreen), window size, V-Sync, frame rate cap |
| Interface tab | interface scale, reduce motion |

- **Presets** set the Lighting, Shadows and Quality sections. **Medium is the
  default and the game's look as it was before there were settings**: every
  technique off. Low lowers shadows, model detail and render scale (75%), and
  smooths edges with SMAA instead of MSAA. High adds ambient occlusion,
  indirect light, contact shadows, glow and SMAA. Ultra has every technique
  on, with 8× MSAA and SMAA. Settings that are no preset's read "Custom".
- **Multi-bounce ambient occlusion** (Godot 4.8) is on in `project.godot`; it
  was off, as in every project made before 4.8. The renderer reads it only at
  start, so it is no setting. With SSAO off it changes nothing that shows.
- **Characters** are kept out of what SDFGI builds (`gi_mode` dynamic, for
  every skinned mesh and everything on a skeleton's bones, such as a held weapon
  or a helmet): they take bounced light, but leave no ghost behind when they
  walk on.
- **Contact shadows are not blurred** (`shadow_contact_shadows_blur` 0): the
  blur is a noise pattern that only temporal anti-aliasing hides.

[`tools/review_graphics_settings.gd`](../tools/review_graphics_settings.gd)
renders the village with each technique on alone and with the presets, and
times a frame of each. By day, over the square and by the entrance path:

![The square: each technique alone, and the high and ultra presets](images/settings_techniques_square.jpg)

![A character, an oak and a berry bush: each technique alone, and the high and ultra presets](images/settings_techniques_close.jpg)

A frame at 1920 × 1080 on an RTX 5070 Laptop GPU, in milliseconds (16.7 is
60 fps), each technique at high:

| | Square | Character |
|---|---|---|
| Defaults (medium) | 1.0 | 1.5 |
| SDFGI | 3.1 | 3.8 |
| SSAO | 1.7 | 2.3 |
| SSIL | 1.7 | 2.4 |
| SSR | 1.6 | 2.1 |
| Contact shadows | 1.5 | 2.1 |
| Volumetric fog | 1.2 | 1.7 |
| Glow | 1.2 | 1.8 |
| Low | 0.7 | 1.0 |
| High | 2.7 | 4.0 |
| Ultra | 6.5 | 8.0 |

What the techniques do to the current art: the hair, the leaves and the
terrain hold up with each of them. Reflections and glow show little by day,
because hardly anything in the village is smooth or bright enough yet.

**Shade with global illumination** (#251, #252, #254). SDFGI takes the place of the
ambient light, the even blue-grey that keeps skin and bark their own colour in
shade. What it measures instead is much darker and has the ground's colour,
and light from the sky's ground half leaks up through the terrain, which is
one thin sheet. So shaded skin went orange, or brown at dusk, bark olive,
and props and the ground nearly black at dusk and at night.
Four things put it right, none of which does anything with SDFGI off:

- The painterly shaders add a soft, cool **fill light** while SDFGI is on
  (`painterly_gi_fill()` in
  [`painterly_light.gdshaderinc`](../scenes/shaders/painterly_light.gdshaderinc)):
  part of the ambient light, as bright as the sun is by day and at dusk. As
  the sun fades to moonlight it dims less than the sun does (`gi_fill_night`,
  #254), because the ambient light does too; without that, characters and
  bark were darker at night than with SDFGI off. A shader can neither
  read nor weaken SDFGI's own light. `GraphicsApplier` tells the shaders
  through the global uniform `gi_fill`. Taking this fill from the fill lights
  below was tried: scaled for the day, it was too bright at dusk and at night.
- Every other material (the starter sets' props, the terrain) has no shader of
  ours to do that in, so three **fill lights** do it: `GiFill1` to `GiFill3` in
  `world_environment.tscn`, in the group `gi_fill_light`, which
  `GraphicsApplier` shows only with SDFGI. They are directional lights
  without shadows, highlights or bounce, from three sides and low (10°), so
  they light upright sides evenly and the ground about half as much, which
  is what each lacks. They have the ambient light's colour, and `SunCycle`
  dims them at night as it dims the ambient light. The painterly shaders
  ignore them (`painterly_light()`), and know them by having no specular
  light: **a sun must have some**.
- The sun bounces less off the ground (the sun's `light_indirect_energy`,
  0.3 in `world_environment.tscn`).
- SDFGI's occlusion is on there, which stops most of the leak.

SDFGI's own energy (0.5 to 2) and bounce feedback (none) were tried first, and
did not bring the colour back. The painterly shaders' fill, by day and at dusk,
on dirt and on grass (before the fill lights):

![A character on dirt and on grass, by day and at dusk: the defaults, and SDFGI and ultra before and after #251](images/settings_sdfgi_shade.jpg)

The fill lights, by day, at dusk and at night:

![The barrel, the bushes and the ground by day, at dusk and at night: the defaults, and SDFGI and ultra before and after #252](images/settings_sdfgi_fill_lights.jpg)

The painterly shaders' fill at dusk, at sunset and at night:

![A character, bark and a barrel at 19:00, 20:00 and 23:00: the defaults, and SDFGI and ultra before and after #254](images/settings_sdfgi_night_fill.jpg)

### Anti-aliasing

Two settings (#212), because they smooth different edges:

- **MSAA** (off, 2×, 4×, 8×; 4× by default) smooths the outlines of models,
  and the hair's strands through alpha to coverage. Without it the hair falls
  back to a plain cut ([Hair and beards](#hair-and-beards)).
- **Edge smoothing** (off, FXAA, SMAA; off by default) is a filter over the
  finished image. It is what smooths the other cut-out materials: the leaf
  cards, eyebrows and eyelashes are cut with an alpha scissor, so their edges
  are equally hard at every MSAA level. SMAA keeps the painting sharp; FXAA
  softens it a little.
- **TAA is not offered.** It smeared faces while the camera moved, and leaves
  in the wind, whose sway gives the renderer no motion vectors.

![The hair, brows, lashes and an oak's leaves at each level of anti-aliasing](images/settings_anti_aliasing.jpg)

In milliseconds a frame, as above:

| | Square | Character |
|---|---|---|
| MSAA off | 0.8 | 1.2 |
| MSAA off, SMAA | 0.9 | 1.2 |
| MSAA 2× | 0.9 | 1.3 |
| MSAA 4× (default) | 1.0 | 1.5 |
| MSAA 4×, SMAA | 1.1 | 1.6 |
| MSAA 8× | 1.1 | 1.7 |

FXAA costs no more than SMAA. The icons, portraits and review renders keep
4× MSAA, whatever the player chose.

## World

- **One hand-authored map**, authored by Claude, **grown incrementally** over the
  course of the project.

### World data

The authoring AI writes the world as **JSON under `data/`** (not Godot `.tres`
resources: JSON is easy to write, diff and review, and matches the save
format). The `WorldData` autoload (`scripts/world/world_data.gd`) loads it at
startup and validates it: required fields and their types, unique ids (an
NPC's or faction's id matches its file name), and references that resolve
(scopes, factions, relationships, schedule places, models). Each problem is reported
as one line naming the file.

- `data/lore/world.json`: the **lore bible**: `name`, `premise`, `balance`,
  `history`, `magic_and_technology`, `tone`. It goes into every NPC prompt, so
  it holds only what everyone in the realm knows, in under 220 words.
- `data/lore/scopes.json`: the **[knowledge scopes](#knowledge-scopes)**, as
  `{"scopes": [{"id", "kind", "name"}]}`. The kind is `place`, `trade`, `rank`
  or `route`. The name completes "You know … in depth."
- `data/lore/entries/<id>.json`: one **lore entry** each: `id`, `name`,
  `aliases` (other words a player may use for it; may be empty), `scopes`
  (one or more scope ids), optionally `summary` (one line, at most 160
  characters) and `text` (in full, at most 500 characters, and complete on
  its own: it replaces the summary). Every village and every named place is a
  lore entry too, made from its own file, with its description as the text.
  - Entry, village and place ids share one id space. Two entries that share a
    scope may not share a name or alias (ignoring case and "the"); entries in
    different scopes may, since every village has its well.
  - Avoid aliases that are everyday words ("well", "kettle"): any line with
    that word brings the entry up. Use "the well".
  - To add a region: add its scope, its village and entries in that scope, and
    give the scope to the NPCs who know it, at `rumour` for those far away.
- `data/factions/<id>.json`: `id`, `name`, `summary` (one line), `description`,
  `aims`.
- `data/places/<village id>.json`: a village (`id`, `name`, `description`,
  `scopes`) and its named `places`, each with a stable `id`, `name` and
  `description`. Place ids are what `walk_to` targets and what the map places
  markers for. Both may have `aliases` and a `summary`, as a lore entry does;
  a place may have its own `scopes` instead of its village's. A village may
  list the ids of its `neighbours`, where its [news](#world-events) goes as a
  rumour; naming it on one side is enough. Its `law` says who keeps
  [the law](#the-law) there, and how:
  - `enforcer`: `council`, `reeve`, `watch` or `none`. With `none` it has no other
    fields; a village without a `law` has none either.
  - `called` ("the village council", as it reads in a sentence), `manner` (how it
    judges, in a sentence or two, for the request), `members` (the NPCs who hold
    the authority; they live there, and the first one takes the fines) and `seat`
    (the place there where they sit).
  - `crimes`: `{event kind: weight}`, 1 to 100 as for [events](#world-events); no
    good deeds and no reports.
  - `penalties`: those it can use, each once. `restitution` and `fine` need the
    `fine`, `{"item_id", "weight_each"}`: one of that item for every so many
    points of weight. `call_watch` needs a neighbour whose enforcer is a `watch`.
  - `petition`, which `banish` needs: how a banished player pleads to come back,
    `{"by": "go_between", "npc", "place"}`, an NPC who is no member and whose
    schedule goes to that place, or `{"by": "letter", "place"}`; not at the seat.
- `data/npcs/<id>.json`: `id`, `name`, `race` (a plain string; the playable
  races are human, elf and dwarf, and the rest of the race list is an
  [open question](#open-questions)), `age`, `role`, `faction` (an id, or
  `""` for none), `appearance`, `personality`, `speech_style`, `backstory`,
  `secrets`, `goals` and `knows` (lists of strings; `knows` is for personal
  knowledge; `secrets` [may be empty](design/npcs.md#every-resident-has-a-full-sheet),
  once #257 lets it), `scopes` (`{scope id: depth}`, each `deep`, `common` or
  `rumour`), `relationships`
  (`{"npcs": {id: attitude}, "factions": {id: attitude}}`, and optionally
  `"ties": {npc id: "kin" or "friend"}` for the few who hear its
  [news](#world-events) first; on one side is enough), `schedule` (a place
  id for each of `morning`, `afternoon`, `evening`, `night`), `inventory`
  (`[{"item_id", "count"}]`, each id a material or an item from `items/`),
  and optionally `model` (a KayKit Adventurers stand-in body: `Knight`,
  `Mage`, `Rogue` or `Barbarian`), `quest_giver` with a `quest_seed` idea,
  and `body` (#41): the NPC's look on the [base body](#player-character).
  - `body` is a `CharacterAppearance` dict (`race`, `sliders`,
    `skin_color`, `eye_color`, and optionally `hair`, `beard` and
    `hair_color`) plus
    an optional `equipment`, `{slot: item id}` (`chest`, `head`, `weapon`).
    The authoring AI writes it together with `appearance`, so the model and
    the text the runtime AI reads agree: its hairstyle and beard are the
    styles of [Hair and beards](#hair-and-beards) nearest what the text
    says (Brannoc's beard braided with iron rings is the braided beard).
    What the text names that the body cannot show yet (an apron, a long
    cloak, rings in a beard) stays in the text only.
  - Validation, one line per problem naming the file: the body's race is
    one of `characters/races.json` and the NPC's own `race`; each slider is
    known, a number, and in the race's range (race-only sliders only for
    their race); the colours are colours; the hairstyle and the beard are
    `""` or styles of their kind in `assets/hair/`; only known fields; and each
    equipment item is a ready-made item of a worn base type, in a known slot
    that is its base type's.
  - **Every sheet says how the NPC takes pressure**, in a sentence in its
    `personality`: does a threat frighten it, harden it, leave it cold, and does
    it talk afterwards? Nothing enforces it, but it is all that decides who
    gives in to a threat ([Conduct](#conduct)).
  - `model` stays as the fallback for an NPC without a `body`; an NPC with
    one keeps it too.
- `data/items/base_types.json`, `materials.json` and `items.json`: the base
  item types, the materials and the ready-made items (see [Items](#items)).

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
  collider each. A model with LODs (meshes with visibility ranges, like the
  trees' `_LOD0` to `_LOD2`) keeps them: each mesh's `MultiMeshInstance3D`
  gets its range, cut at the Scatter's own `visibility_range` (a LOD that
  would start past it is not built). A `MultiMeshInstance3D`'s range is
  measured from the centre of its box, so a whole tile swaps LOD at once;
  such models are tiled by `lod_chunk_size` (16 m), so a copy swaps within
  about 11 m of its LOD distance, and every mesh of a tile shares one box,
  so the trunk and the leaves swap together (#98). Gears, pipes and a boiler stand round Fizzwick's workshop.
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
- **Material pickups**: each area's `Pickups` node holds the
  [material pickups](#items) found there.
- **Crafting bench**: the `crafting_bench` place has the Kenney workbench
  (`scenes/world/crafting_bench.tscn`), an `Interactable` that opens the
  [crafting panel](#crafting).
- **Navigation**: each area's navigation mesh is baked from its static
  colliders when the map loads, on a worker thread (about 1.5 s), so it never
  goes stale; `Village.navigation_ready` says when paths can be found. Agents
  are 0.5 m in radius and 2 m tall, climb 25 cm and slopes up to 45°.
- **Cost**: at 1920 × 1080 with V-Sync off and no frame cap, a frame takes
  1.5 to 1.9 ms (about 520 to 660 fps; under 1 ms of it on the GPU) on an RTX
  5070 Laptop GPU, against 16.7 ms at the 60 fps cap. Draw calls stay under
  500.

![The village square](images/village_square.jpg)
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

**Status (2026-12-12, after #16): playable.** Every item above is done:

- [x] CLI bridge proof: `scenes/debug/npc_chat_debug.tscn` (#5, #6).
- [x] Walk around Mossbrook in third person (`scenes/world/village.tscn`).
- [x] Four NPCs to talk to in free text, who remember the player across
  saves ([Conversation](#conversation), [NPC memory](#npc-memory)).
- [x] Marta, the quest giver, offers a quest of her own making, which can be
  accepted, done, saved part way and turned in for a reward
  ([Quests](#quests)).
- [x] The crafting bench with AI-judged crafting and a recipe book
  ([Crafting](#crafting)).

## Tech choices

- **Godot 4.x**, standard (non-.NET) build. The project is on **Godot 4.8**
  (4.8-stable), installed from the official Linux binary, not the Flatpak,
  whose sandbox would block the game from spawning the host's `claude` CLI.
  CI pins the same version in `.github/workflows/ci.yml` (`GODOT_VERSION`).
- **GDScript**. Not C#, which would need the .NET build of Godot.
- **Renderer**: Forward+ (decided 2026-12-20: Godot 4 has no deferred
  renderer, and the player has no choice of renderer), with V-Sync on and the
  frame rate capped at 60 by default (see [Settings](#settings)). The
  target hardware is a laptop with a dedicated GPU (see
  [Art direction](#art-direction)). 3D is drawn with 4× MSAA by default
  (#203), because the procedural hair's strands are cut out by alpha to
  coverage; the player can change it ([Anti-aliasing](#anti-aliasing)).
- **Blender**, run headless from scripts, is a build-time tool for making
  and cleaning up assets, with MPFB for the base body. The game never needs
  it at run time, and CI never runs it: it is not a gate.
  - **Versions**: Blender **4.2 LTS or newer** (the dev machine has 5.2.4
    LTS) with the **MPFB 2.0.18** extension (build 20261010), installed from
    extensions.blender.org into the user's Blender:
    `blender --online-mode --command extension install --sync --enable mpfb`.
  - **Convention**: scripts live in `tools/blender/*.py` and run through
    [`tools/blender/run.sh`](../tools/blender/run.sh)
    (`tools/blender/run.sh <script.py> [args…]`), which finds `blender`
    (or `$BLENDER`), checks the minimum version and runs the script with
    `--background --python`. It loads the user's
    preferences, not `--factory-startup`, so MPFB is enabled. Scripts take
    their settings from code or data files, never from a hand-edited
    `.blend`. Generated assets are committed, as with
    `tools/generate_props.gd`, and listed in the
    [asset manifest](#asset-lifecycle); an approved one is not rebuilt.
  - **Smoke test**: `tools/blender/run.sh tools/blender/smoke_mpfb.py`
    builds a default MPFB human with the game-engine rig, exports a `.glb`
    to a temporary directory and prints its counts (14,517 vertices,
    53 bones, 8 blend shapes, which are MPFB's macro targets). The `.glb`
    imports into Godot with a `Skeleton3D` and a skinned mesh.
  - **Base body**: `tools/blender/run.sh tools/blender/build_base_body.py`
    rebuilds `assets/characters/base_body/` (see
    [Player character](#player-character)), with the slider blend shapes
    and their joint manifest (`blend_shapes.json`). It takes about 25 s; the
    `.glb` is about 12 MB, as 95 blend shapes with normals (the local face
    shapes are stored sparse). A rerun writes the same bytes: the script
    writes its PNGs and manifest itself, and its occlusion rays follow a
    fixed pattern. Like the gear's (#59), that is only a convenience while
    iterating, not a requirement: the base body is approved, and rebuilding
    it takes an issue with a reason (see
    [Asset lifecycle](#asset-lifecycle)). It fails when a face shape moves
    the cranium;
    `--check-face-target NAME` adds an MPFB target as an extra face shape,
    to see that check fail (with `--out` a scratch directory). The body is
    one asset, `base_body`: without `--only base_body --force` the script
    leaves the approved body alone.
  - **MPFB assets and licences**: the base mesh, its targets (the slider
    shapes) and the built-in rigs with their weights, the game-engine rig
    included, ship inside the extension and are **CC0** (MakeHuman released
    them as CC0 in 2020). So a rigged base body needs **no asset pack**. The
    eyes, eyebrows, eyelashes, teeth, tongue and skins a presentable body
    needs come from the **MakeHuman system assets** pack
    (`makehuman_system_assets_cc0.zip`), whose 94 assets are all **CC0**; it
    is installed on the dev machine (MPFB's "Load pack", into the
    extension's user data). The optional packs are mixed: Skins 01–03,
    Eyebrows 01, Eyelashes 01 and Underwear 01 and 04 are CC0, but others
    are **CC-BY** (among them Bodyparts 02, 03 and 06, and Underwear 02 and
    03), and using an asset from one needs a [`CREDITS.md`](../CREDITS.md)
    row. The asset packs page
    (<https://static.makehumancommunity.org/assets/assetpacks.html>) lists
    each pack's licence. MPFB's own code is GPL-3.0-or-later; it is a tool and is not
    shipped with the game.
  - **Gear**: `tools/blender/run.sh tools/blender/build_placeholder_gear.py
    --only ID` models, prepares and fits a placeholder piece in
    `assets/gear/` (the others are approved, and the script refuses to
    overwrite them without `--force`). `tools/blender/run.sh
    tools/blender/fit_gear.py --all --force` refits every piece from
    `assets/gear/src/` without modelling it again (after a base-body
    change), and `fit_gear.py --mesh FILE --spec FILE.json` prepares and
    fits a piece modelled elsewhere. See [Gear](#gear) and
    [Asset lifecycle](#asset-lifecycle).
- **AI asset pipeline** (#42): Python scripts in `tools/asset_pipeline/`
  that run on a rented GPU (vast.ai): Z-Image Turbo for text to image,
  Pixal3D for image to 3D, set up by `setup_instance.sh`, on an instance
  `vast_session.py` rents, checks and destroys through vast.ai's CLI
  (`vastai`, on the owner's machine; #86); and
  `tools/blender/cleanup_generated.py`, run locally through `run.sh`. Like
  Blender, they are build-time tools and not a gate; their `--dry-run`s,
  which need only Python's standard library, are covered by the asset test
  `tests/assets/test_asset_pipeline.gd`, and `vast_session.py`'s runs, against a
  fake vast.ai CLI, by `tests/assets/test_vast_session.gd` (asset tests run
  only when asked for or when a change touches an asset tool or an asset;
  see [Asset lifecycle](#asset-lifecycle)). `tests/assets/test_cleanup_generated.gd`
  covers the cleanup's runs with a fake Blender, so in CI too; where Blender is
  installed, the other `tests/assets/test_cleanup_*.gd` scripts clean up a
  scripted messy chest and shrub (#88), square up a scripted leaning box
  (#102) and round up a scripted oval barrel (#126), among others;
  `tools/render_cleanup_review.gd` renders the results for review. The
  runbook is
  [`ASSET_PIPELINE.md`](ASSET_PIPELINE.md); the licences are in
  [AI pipeline licences](#ai-pipeline-licences).
- **Trees**: [Cosmo Tree Gen](https://github.com/FrogCosmonaut/cosmo_tree_gen)
  1.1.1 (MIT), vendored in `addons/cosmo_tree_gen/`; used at build time by
  `tools/generate_trees.gd` (see [Trees and foliage](#trees-and-foliage)).
- **glTF**: Godot's own importer, plus the project's editor plugin
  `addons/khr_mesh_quantization/`, which lets it read files that require
  KHR_mesh_quantization (the procedural hair; see
  [Hair and beards](#hair-and-beards), #211).
- **Tests**: [GUT](https://github.com/bitwes/Gut) 9.7.1 (MIT), vendored in
  `addons/gut/`. The live-LLM tests (scripts that extend `LlmTest`) are
  skipped in CI and run weekly on the owner's machine instead, from a systemd
  user timer (`tools/run_llm_tests.sh`, `tools/systemd/`), with the `claude`
  CLI logged in there: no API key and no cloud runner. A failure files a `bug`
  issue (decided 2026-12-13; see
  [`CLAUDE.md`](../CLAUDE.md#tests-that-need-the-runtime-ai)). Locally,
  `tools/run_tests.py` shares the test scripts out over a few Godot
  processes, each with its own `user://` (#181); CI runs them in one. The
  asset tests (`tests/assets/`) run only when asked for, or when a change
  touches an asset tool or an asset (#237; see
  [Asset lifecycle](#asset-lifecycle)). The
  gates can run in two worktrees at once (`/work-issues` lanes, #106): each lane
  sets its own `XDG_DATA_HOME`, so its `user://` is its own; see
  [`CLAUDE.md`](../CLAUDE.md#parallel).

## Open questions

These are not decided. Do not resolve them without the owner; when one is
settled, move the decision into its concept's file
([`docs/design/`](design/README.md)).

- **Asset triage**: the [queue and triage](#queue-and-triage) workflow is a
  work in progress. Still open: how often a `cleanup:<defect>` tag must
  recur before it becomes a pipeline issue, and after how many sessions the
  owner stops auditing Claude's culling.

- **Live vs. pre-generated content**: how much world content is generated live
  during play versus pre-generated at build time. The current lean is "a lot at
  build time".
- **Combat design**: combat exists but is rare. Nothing is designed yet. How
  the player gains moves is recorded in
  [`PROGRESSION.md`](PROGRESSION.md#fighting); they need a fixed list of
  effects the engine can execute
  ([what it depends on](PROGRESSION.md#what-it-depends-on)). The combat design
  itself stays open.
- **Race list**: the first races are decided (human, elf and dwarf; see
  [Player character](#player-character)). Still open: which races come next,
  including a **gnome** (Fizzwick, in `data/npcs/fizzwick.json`, is one) and
  the clockwork/automaton race.
- **Gear and NPCs**: can an NPC `give_item` gear it is wearing, and is a gear
  item given to an NPC worn? (See [Gear](#gear).)
- **NPC weapons on display**: is an NPC's weapon always shown, or can it be
  stowed or sheathed (on the back or belt, or not shown) and drawn when
  needed? There is no stowed state yet: for now a worn weapon is always shown
  in the hand (see [NPCs in the village](#npcs-in-the-village)).
- **Guards**: armed NPCs whose job is to carry weapons, and what that means
  for their schedules and behaviour; and what needs combat: `arrest`,
  resisting it, and a watch that comes after the player. (What the law does
  without fighting is built: see [The law](#the-law).)
- **Villagers under attack**: how villagers react, there and then, if the
  player attacks them. There is no combat against NPCs yet; this belongs
  with **Combat design** above. What they learn of it and how the village
  responds afterwards is decided (see [World events](#world-events)), and
  so is that kin may take revenge where the law does nothing, once combat
  exists.
