# Runtime AI

The AI the game asks during play: which AI it is, how a call is made and what
it costs, and how the engine checks everything it proposes.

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
  | a craft judged a success has no item, so it fails (#190; since [fixed](crafting.md)) | 8 of 20 | 9 of 20 | 7 of 20 |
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
  **How many pieces it comes in is not ours to decide** (#558). The API sends
  them in bursts: in six replies on 2027-01-01 (Sonnet 5.6, Claude Code 2.1.358)
  a speech had 17 to 24 pieces, and 7 to 11 of them arrived together, after
  0.25 to 0.4 s of nothing. The bytes reach the CLI's socket that way, so neither
  the CLI nor the machine holds them back. All that is there when a frame is
  drawn shows at once, so the line grew only 4 to 16 times, and it can be as few
  as two; until 2026-12-21 it was 10 to 36 times. What streaming gives the player
  is the start of the reply about 1.5 s after asking, while the rest is still
  being written, and that is what `tests/test_conversation_live.gd` checks.
- **A request ends with the reply, not with the process** (#565). The CLI stays
  alive for a while after its last line, the `result` envelope: 0.66 to 0.72 s in
  four requests on 2027-01-01 (Claude Code 2.1.358), of about 3 s in all. So
  `ClaudeCliProvider` finishes a request, streamed or not, as soon as that line is
  there, and the player can answer while the process ends by itself: in three
  turns after the change the reply was whole after 2.5 s, and the process lived
  3.0 to 3.1 s.
  - **The exit code doesn't matter once there is an envelope.** One without an
    error is the whole reply, and it is checked against the schema as always; what
    goes wrong in the process after that only gives a warning in the log. Without
    an envelope the exit code and stderr make the error, as before.
  - **A process that is ending doesn't count against the 2 requests at once**, or
    a next turn could have to wait for it.
  - **None stays behind.** One that is still there at its request's timeout is
    killed; so is the oldest when more than 2 (`max_concurrent`) are ending, so
    that a CLI that hangs can't fill the memory; and all of them when the game
    quits.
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
[world data](world-building.md#world-data): the lore bible, the NPC's village and its named
places (the ids `walk_to` targets), the lore entries in its
[scopes](knowledge.md#knowledge-scopes), its faction, its own sheet, and its
relationships to the other NPCs and factions, what it carries now (its
[inventory](items.md), as item ids, the ids `give_item` takes, with the name
where the id does not say it), who the player appears to be (their race and build, and their
name only once the NPC has learnt it; see
[Player character](player-character.md)), what they wear and carry, [the weather](sky-and-weather.md#the-weather) where
they are out in it, who else is
within earshot and what they are known for ([Conduct](law.md#conduct)), how far it
suspects them of something ([Suspicion](law.md#suspicion)), what it
remembers of the player ([NPC memory](npcs.md#npc-memory)),
what it knows of what has happened ([World events](knowledge.md#world-events)), and what
it knows of the player's [quests](quests.md) (its own offer or quest under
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
[what the NPC would know](knowledge.md#knowledge-scopes). The lore bible shrank from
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

**A hearing (#122)** adds the brief of [the hearing](law.md#the-council-hearing), about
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

**Strange weather (#388)** is one more line of lore for everybody (54 characters) and one more
[material](items.md) to fetch (12). [What falls](sky-and-weather.md#magical-weather) adds at most about 100 to the
situation, only out in it. It was paid for by cutting words that said the same twice in the reply format and in the `refuse`,
`remember`, `lookup`, `give_item` and `offer_quest` lines. The budget did not move. With the news and the situation, Elowen's fullest prompt
is at the budget, and keeps about 400 characters of the summary, the least that the test allows: **the next thing has to be paid for as well**.

**Response schema** (passed to the provider as JSON Schema):

```json
{
  "mood": "neutral | happy | annoyed | angry | sad | afraid | curious",
  "speech": "string",
  "attitude_delta": "number (optional)",
  "conduct": { "kind": "insult | threat | extortion | kindness", "severity": "1 to 3" },
  "will_tell": "no one | friends | everyone",
  "suspicion_delta": { "event": "event id", "delta": "-20 to 20" },
  "actions": [ { "type": "string", "...params": "..." } ]
}
```

`mood`, `speech` and `actions` are required. The mood comes first, so that the NPC's
face shows it while the speech streams in (#286); nothing breaks when a model answers in
another order. `attitude_delta` is how much the
exchange changed how the NPC feels about the player; the engine rounds it and
bounds it (see [NPC memory](npcs.md#npc-memory)), and the prompt asks for a whole
number from -10 to 10. It is a number rather than an integer in the schema so
that a reply with `2.5` is not thrown away whole. `conduct` and `will_tell` are
optional too: how the player treated the NPC, and whom it means to tell (see
[Conduct](law.md#conduct)). So is `suspicion_delta`: how the player's account of
something moved the NPC's suspicion of them (see [Suspicion](law.md#suspicion)); the
prompt asks for it only while there is a matter it can be about. At
[a hearing](law.md#the-council-hearing) the schema also requires a `lean`: `acquit`,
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
| `lookup`      | `topic` (an entry's id, name or alias): think back on something the NPC knows in depth; see [Lookups](knowledge.md#lookups) |
| `walk_to`     | `target` (a named place id)                     |
| `give_item`   | `item_id` (string), `count` (whole number ≥ 1, default 1) |
| `offer_quest` | `title`, `description` (strings), `objectives` (1–3), `reward`: see [Quests](quests.md) |
| `accept_quest` | `quest_id` (optional): the player agreed in words to the NPC's offer |
| `complete_objective` | `quest_id`: the player had the talk another NPC's quest sent them for |
| `complete_quest` | `quest_id`: the player did all the NPC's quest asked; the reward is given |

Validation first checks the params' shape, then asks `NpcWorldHooks` whether
the world allows it (does this place exist, does the NPC own this item). In
the village, `VillageWorldHooks` (from the village's `NpcSpawner`) answers
`walk_to`: the target must be a place the map has a marker for, and an
accepted `walk_to` becomes a goal on the NPC's body (see
[NPCs in the village](npcs.md#npcs-in-the-village)). It answers `give_item` too: the
NPC must carry at least `count` of the item and the player's pack must have
room for them; otherwise the action is dropped with the reason ("Marta
Hollyhock has no "ember_shard"", "… has only 4 "bread", not 50", "the
player's pack is full"). An NPC that [suspects](law.md#suspicion) the player strongly
gives them nothing at all, unless they threatened it. An accepted `give_item`
moves the items from the
NPC's inventory into the player's at once (see [Items](items.md)). The quest
actions are checked and applied by the village's `QuestLog` (see
[Quests](quests.md)). Where there is no map (the plain `NpcWorldHooks`, which
the debug chat uses), `walk_to`, `give_item` and the quest actions are
answered "not supported yet" and dropped. `end_conversation` changes no
game state: the conversation UI closes when it is accepted. `remember` adds
a core fact to the NPC's memory; it is rejected when the fact is not a
string, is blank or longer than 140 characters, is one the NPC holds
already, or the memory is full (see [NPC memory](npcs.md#npc-memory)), and where
there is no memory (the debug chat). `lookup` is rejected unless the topic
is in the NPC's own scopes at deep or common depth, and is listed only for an
NPC that knows a scope in depth; an accepted one makes the turn take a second
request (see [Lookups](knowledge.md#lookups)). Unknown action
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
(see [First milestone](../DESIGN.md#first-milestone)): free-text chat with any NPC from
the world data, picked in a dropdown, switchable between the fake and the
Claude CLI provider, with a spinner that keeps turning while a request runs.
