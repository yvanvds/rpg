# Quests

Quests that come out of a conversation, orders and penances, and the journal.

Quests come out of conversation, not a dialogue tree: an NPC proposes one
with the `offer_quest` action, and the engine checks it and owns its state
from then on ([AI proposes, engine disposes](runtime-ai.md#ai-proposes-engine-disposes)).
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
[open question](../DESIGN.md#open-questions)).

**Offering** (`QuestLog`, `scripts/quests/quest_log.gd`, one per village):
`offer_quest` carries `title`, `description`, `objectives` and `reward`. The
reward is items from the NPC's inventory (`{"item_id", "count"}`, up to 10),
or an item it makes for the player (`{"crafted": {base_type, name,
description, tint, stats}}`), held to a small power budget of **20** (a tier-1
craft's cap) and tier 1 by the crafting rules (`CraftingRules.item_within_budget`;
see [Crafting](crafting.md)); its id is `quest_<quest id>`. The engine checks
the proposal: every target must exist (item and material ids, NPC ids, place
ids; a name such as "Glowcap", "Elowen" or "the forest edge" is accepted for
its id, but only a whole one: a `glowcap_soup` is not taken for a glowcap), fetch counts are 1 to 10, a deliver must be something the giver owns
and go to another NPC, a talk must be with another NPC, and the giver must own
the reward and what it hands over. An invalid proposal is rejected with the
reason ("objective 1: unknown item "dragon_egg"") and dropped; the NPC's
line still plays. Each NPC has at most one quest under way: while the
player is on one of its quests, it cannot offer another, and a new offer
replaces one the player has not answered. The quest giver's prompt carries
its quest seed (see [World data](world-building.md#world-data)); any NPC may offer quests, held
to the same checks.

**Accepting**: the offer shows as a quest card in the
[conversation](conversation.md), with Accept and Decline. Agreeing in words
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
fact in its [memory](npcs.md#npc-memory) ("Did the task I set them, "<title>", and
got their reward"), through `remember`'s checks. Nothing fails a quest yet;
`QuestLog.fail` gives a held reward back to the giver for when something
does.

**Orders** (#121): whoever keeps [the law](law.md#the-law) can put an order on the
player (`QuestLog.impose`; `Quest.ordered_by` says who). It is active at once,
cannot be declined, has no reward, does not count as its giver's quest, and is
completed as soon as its objectives are done. Its fetch may take something else
instead ("Bring Iron sword (or 8 × Oak branch) to Brannoc Ironvein"). The HUD says
"By order of the village council" and "Order fulfilled", and the Journal names the
authority where a quest names its giver. A summons has an objective only an order
can have, `hearing` (`place_id`), done when [the hearing](law.md#the-council-hearing) is
over.

**Penance** (#123): while a ban is in force, what those who can lift it offer is a
penance (`Quest.penance`): accepted, done and turned in as any quest, but without a
reward. The quest card says "Penance, offered by …", and the Journal "No reward:
this is a penance". See [Ways back](law.md#ways-back).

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
section of `world.json` (see [Save files](saves.md)).

![Marta offers a quest of her own making: the quest card](../images/quests_card.jpg)
![The Journal, part way through: the forest edge visited and struck through, the glowcaps still to find](../images/quests_log.jpg)
