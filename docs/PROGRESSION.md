# Character progression

This is the source of truth for how the player's character grows: by learning,
instead of by levels. It belongs to [`DESIGN.md`](DESIGN.md), which covers the
rest of the game. When a decision here changes, update this document in the
same change that implements it.

**Recorded 2026-12-15 (#127); nothing here is built yet.** Every item has one
of three statuses:

- **Decided**: the owner chose it.
- **Direction**: proposed in the design discussion and liked by the owner; the
  details are still open.
- **Candidate**: an idea, not chosen yet. Don't build it without the owner.

A status covers the points nested under it. Text without one gives reasons or
context, and decides nothing by itself. What isn't settled is listed under
[Open questions](#open-questions).

## Principles

- **Decided: no levels and no generic experience points.** The character
  learns, and each field is learned in its own way.
- **Decided: a patient character can master everything** with enough effort. No
  field locks another out.
- **Direction: each field is learned through a different kind of talk**, with
  its own idea of truth. The player describes something in words to someone who
  judges it, and the words define what they get (an item, a spell, a move).
- **Decided** (a rule of the whole game):
  [AI proposes, engine disposes](DESIGN.md#ai-proposes-engine-disposes) holds
  throughout. The engine owns skill, respect, deeds and insights; the model
  judges and proposes, and the engine checks and applies. An NPC can't be
  sweet-talked into teaching more than it knows.

The joke at the heart of it: **mages and crafters really learn; fighters just
boast hard enough.**

## Skill and ingredients

Skill alone isn't enough of a limit: once it is high, every attempt succeeds,
and a mage or fighter could invent spell after spell. Crafting doesn't have
that problem, because materials run out. Generic skill points were considered
and rejected: they are experience points under another name, and they are
interchangeable (clear dens, buy spells). So **every field spends an ingredient
of its own**:

| Field | Ingredient | Comes from |
|---|---|---|
| [Crafting](#crafting) | materials | gathering |
| [Fighting](#fighting) | **deeds** | notable fights: the first den, winning while outnumbered, beating someone better |
| [Magic](#magic) | **insights** | books, talks with mages, strange sights (the standing stones at full moon) |

- **Decided**: learning a move or a spell uses up deeds or insights.
- **Direction**:
  - Deeds and insights have tiers, like materials, and a power budget like
    [crafting's](DESIGN.md#crafting). **Skill (or respect) decides whether it
    works; the ingredient decides how strong it can be.**
  - Routine doesn't count: the tenth identical goblin is practice, not a deed.
    This prevents farming.
  - The supply never runs dry: besides books, which are finite, there are
    renewable sources (new dens, rare events, rival fighters, seasonal sights).
  - The player can know everything but has only a handful of moves and spells
    **ready** at a time.

## Crafting

- **Decided**: crafters and trainers teach the basics, and doing it makes you
  better.
- **Direction**: the model rates how difficult the idea is, and the engine
  compares that with the skill. There is no dice roll:

  | The idea is… | Result |
  |---|---|
  | within the skill | a clean item |
  | a bit beyond it | it works, with a **quirk** (goggles that hum near cats) |
  | well beyond it | materials lost, but something is learned |
  | nonsense | nothing lost, nothing learned |

  Making a known recipe from the recipe book teaches nothing.

This would change the current failure rule in
[DESIGN.md, "Crafting"](DESIGN.md#crafting) (a failure keeps the materials).
That rule **stays as it is** until an issue builds this.

## Magic

- **Decided**:
  - A few basic spells can be taught.
  - Magic skill grows by reading books and talking to mages.
  - **Spellcrafting** is the skill of making new spells: the player explains
    the spell they envision, in detail, to an expert mage, and a higher skill
    means a better chance of success.
- **Direction**:
  - Books hold actual rules of magic, consistent but sometimes contradicting
    each other, so the *player* really learns.
  - The mage checks whether the spell follows from the insights it is built on.

## Fighting

- **Decided**:
  - The player practises on training dummies, in brawls and in the few monster
    dens far from the city. That earns **respect** from other warriors, not
    moves.
  - Then they **boast** to a warrior about a move they never did (a leg sweep).
    With enough respect the warrior may believe it, and *that* grants the move.
  - Every boast is a lie: the player cannot do the move beforehand.
- **Direction**:
  - A boast embellishes a real deed, and a told story is used up.
  - The warrior weighs respect (the engine's) and plausibility (the model's
    judgement, against the player's real record). A boast that isn't believed
    costs respect.
  - The story can grow as it spreads: a stranger later asks about "three men at
    once", and confirming it upgrades the move.
  - Witnesses who know better spoil a boast.

## The journal

- **Decided**: a journal shows the **untold stories and unused insights**, and
  the player picks from it what to spend.
- **Direction**:
  - Used entries stay and show what they became ("Three wolves at the den. Told
    to the guard captain as: the Leg Sweep."), so it becomes the character's
    biography. The layout can follow the [recipe book](DESIGN.md#crafting)
    screen: a list on the left, details on the right.
  - Skill is never shown as a number. The journal has a page of **opinions**:
    quotes from NPCs (Brannoc: "Knows which end of the hammer to hold.").

## Candidates for more fields

**Candidate**, all of them: none is chosen yet, and the owner picks later.

- **Hedge magic: promises.** Elowen's kind of magic isn't learned but owed: a
  spirit grants a spell for a vow (never carry ember-crystal, leave an offering
  every full moon). Breaking the vow loses the spell. It fits the lore bible:
  spirits "answer to kindness and kept promises".
- **Healing: patients lie.** The player works out what the patient isn't
  telling them.
- **Cooking: other people's memories.** Recreate a dish from a vague childhood
  description. It could reuse most of crafting.
- **Exploring: naming.** A place gets on the map once other people use the
  player's name for it. Exploration is a pillar of the game and has no way of
  learning yet.
- **Gossip: trading.** A secret costs a secret; a betrayed source dries up.
- **Sneaking: not being talked about.** The player improves when someone else
  gets the blame. [World events](DESIGN.md#world-events) rules out a stealth
  system, so this has to work from witnesses and evidence only.

## Much later

**Candidate**, and far past alpha:

- **Apprentices and students**, who can later become **NPC companions**.
  Teaching is never required for mastery, and it has to give the player
  something: a crafting apprentice makes recipes while the player is away, a
  young fighter spreads the player's name, a student's naive question becomes
  an insight.
- **Ritual magic before a jury** at a mage academy: a thesis defence, with
  several mages giving a verdict and the engine counting the votes. The academy
  doesn't exist in the world data yet.

## What it depends on

- **Combat design**, an [open question in DESIGN.md](DESIGN.md#open-questions),
  and a fixed list of **effects** the engine can execute (knock down, stagger,
  disarm; light, push, heal, reveal…). Moves and spells can only be made from
  those, as crafted items are from base types and stats. This is the largest
  piece of work.
- **[Knowledge, events and the law](DESIGN.md#knowledge-events-and-the-law)**:
  - #117 (the event log) is the natural source of deeds and of the player's
    record.
  - #116 and #117 (blurred, spreading news) are what make a boast grow.
  - #119 (witnesses) decides who knows better.
- Crafting quirks and the page of opinions need none of these, so they are the
  likely first steps.

## Open questions

These are not decided. Do not resolve them without the owner; when one is
settled, move the decision into the relevant section above.

1. Which of the [candidate fields](#candidates-for-more-fields) get in?
2. Is respect one value, or one per circle (dock brawlers, the city guard)? How
   does it relate to the village reputation of #118?
3. Should fields get in each other's way (a famous boaster has trouble
   convincing a jury, a vow against ember-crystal hurts a tinkerer), as long as
   everything can still be mastered?
4. Does upgrading a move through a grown rumour cost a new deed? If not, it
   goes around the power budget.
5. Do moves and spells share one list of effects?
6. Can a brilliant description make up for low skill?
