# Crime and the law

What follows when the player does wrong: who saw it, whom they suspect, how the
player's conduct counts, what the law does about it, and the ways back. What
NPCs know of events in general is in [Knowledge and events](knowledge.md), with
the decision all this comes from (#113, 2026-12-15) and its order of work.

## Witnesses and evidence

**As built** (#119; `Witnesses`, `scripts/world/witnesses.gd`, one per village;
what it finds goes in the event log). It follows the principles under
[World events](knowledge.md#world-events): distance, a free line of sight and daylight, with
no vision cones and no stealth. People do not block a line of sight; buildings,
trees and hills do.

- **Theft** is the first crime. Taking [owned goods](items.md) records a `theft`,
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

## Suspicion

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
  [World events](knowledge.md#world-events)). An NPC that **saw** the player do it is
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
  [lookup](knowledge.md#lookups) turn the answer's delta counts, or else the stall's.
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

## Conduct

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
  on its own. In a [lookup](knowledge.md#lookups) turn the answer's counts, or the stall's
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

## The law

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
  [Open questions](../DESIGN.md#open-questions)). Arrest, resisting, the watch, and
  kin taking revenge where the law does nothing all wait for it; the first
  version uses only penalties that need no fighting.

**As built** (#121; `LawBook`, `scripts/world/law_book.gd`, one per village map;
the profiles are the `law` of each village, see [World data](world-building.md#world-data)):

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

- **An order** is a [quest](quests.md) that nobody offered. The player learns of it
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

## The council hearing

**As built** (#122; `Hearing`, `scripts/world/hearing.gd`; the village opens it, the
[Conversation](conversation.md) shows it, and `LawBook.pronounce` makes the verdict):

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
- **The village hears of it**: a hearing is an [event](knowledge.md#world-events) (`hearing`,
  weight 25), with the verdict, known first-hand to the members and whoever is in
  earshot. It is light news, so it goes round in plain words and stays in the
  village. It is nobody's deed: it gives no reputation and no suspicion.
- **Measured** (Sonnet, three hearings each; Brannoc all but sure, but he did not
  see it): silence got `mild` from both members and restitution every time; an
  account that Elowen could vouch for, with an offer to open the pack, got `acquit`
  from both and a dismissal every time.

## Ways back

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
[their memory](npcs.md#npc-memory)):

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
  ([World events](knowledge.md#world-events)):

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
- **Gifts**: the [Conversation](conversation.md) has a **Give** button, which hands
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
