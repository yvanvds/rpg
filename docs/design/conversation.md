# Conversation

Talking to an NPC: the player's free text, the panel it happens in, and what
hides the wait for the AI.

- The player types **free text** to NPCs. There are no dialogue-option menus.
- **UI**: `Conversation` (`scenes/ui/conversation.tscn`, one per village)
  opens when the player uses an NPC's "Talk to <name>". It is the design
  system's Dialogue (see [UI](ui.md)): a framed panel docked at the bottom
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
  (typing does not walk), the mouse is freed, [the camera comes near](#the-camera),
  and the game clock is paused (see
  [Real-time world, slow brain](npcs.md#real-time-world-slow-brain)).
- **Turn flow**: each message is one `NpcBrain` turn on the smart tier, with
  the NPC's context from the world data. Until the reply starts the NPC's
  line is the three-dot thinking indicator ("Marta is thinking"; the dots
  stand still with reduced motion) and the field and buttons are disabled;
  the speech then **streams** into the line as it arrives, and the NPC speaks:
  it [gestures](npcs.md#speaking) until the speech is all there. The reply's mood
  comes in before its speech, and shows at once, in words and on the
  [NPC's face](npcs.md#moods-and-speech).
  Accepted actions are applied through the action registry with the village's
  world hooks; a `walk_to` becomes a goal the NPC walks to once the
  conversation is over, and a `give_item` puts the items in the player's
  pack at once, told under the line and in the history ("Elowen
  Thistlewood gives you Healing salve."). Rejected actions go to the debug
  console only.
- **A turn with a [lookup](knowledge.md#lookups)** has two lines. The NPC's stalling line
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
  [Quests](quests.md)).
- **Giving** (#123): the Give button, beside Speak, opens a modal window with the
  player's pack (`BvList`); Give hands the NPC one of the selected thing
  (`Village.give_gift`), told under the line. See [Ways back](law.md#ways-back).
- **A hearing** (#122; see [The council hearing](law.md#the-council-hearing)) is the one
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
  [Asset lifecycle](assets.md)), so a new NPC's portrait doesn't
  churn the others'; one rendered alone was checked to come out the same
  as in a run that drew others first (#73, which absorbed #68).
  An NPC without one gets `silhouette.png`. Painted portraits are a later
  art task.
- **Session context**: one brain per open conversation, so each prompt's user
  message carries the last exchanges of this conversation
  (`NpcBrain.history`, 12 lines). Earlier conversations reach the NPC
  through its [memory](npcs.md#npc-memory), in the system prompt.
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

![Talking to Marta at the tavern: her reply streams in](../images/village_conversation.jpg)

![The History window: the whole conversation, in order](../images/conversation_history.jpg)

## The camera

In a talk the camera comes near, so that one can read the faces (#314). The owner's
decision of 2026-12-25: **it shows the NPC and the player, both in close-up, unless a building
or a prop makes that impossible.**

- **Both faces, from beside the two.** The camera stands a little on the player's side, so
  the NPC's face is seen more from the front (about 50° aside) and the player's more from the
  side (about 70°). It comes as near as it can with both heads whole, above the panel
  and with some room round them, until the NPC's head takes a quarter of the screen's height.
- **How near that is depends on how far apart they stand**, so the player [steps up to the
  NPC](#the-step-up-to-the-npc). On a 16:9 screen a human NPC's head then takes 25% of the height, against
  21% at 1.6 m and 17% at 2 m. (A narrower screen shows them smaller.) Nearer, one of the two would leave
  the picture.
- **Two of different heights** also have to fit above each other. With more than 40 cm between
  their eyes the lower face goes beside the panel instead of above it, when there is room.
  So do both faces while a quest card makes the panel taller than half the screen.
- **Room for how they sway.** The head of who stands still sways by up to 3 cm to either side. The camera turns aside until the
  lower face is that far clear of the panel beside it, and takes a place only when it can. So the panel never comes before a
  face, and the camera stays where it is, whenever the talk opens (#511). A quest card leaves no room for that:
  the faces are large then, and it may go to another place once.
- **It looks for a free place** (`TalkCamera`): first the side it comes from, then the other
  side, at five angles, then looking down a little more, and then the same nearer with a wider lens.
  A place is free when nothing is between the camera and either face, round the camera, or
  right before the lens. That goes by the colliders, and by the meshes of what has none, such as
  leaves, or sticks out of its collider, such as a roof (`SightBlockers`).
- **Where there is no such place**, between two walls, the NPC's face comes first: past the player's
  shoulder, on either side, and otherwise from beside their head. When nothing at all is
  free it looks through the player's eyes.
- **During the talk** it stays where it is, and follows gently when somebody moves. When something stays in
  the way for a moment, someone who comes to stand there, it goes to another place;
  from a lesser place it goes back to one that shows both faces as soon as there is one.
- **No jumps.** It eases in from where the player's camera was, in about a second, and back to it
  after the talk, while the player already has the controls. On its way it goes round the player,
  on the side where the NPC isn't, and comes nearer where a wall is in its way: in one bend that
  begins before the wall, and at an even pace, at any frame rate (#351). The player turns to
  the NPC as they would by themselves. Nameplates are away meanwhile: from so near they
  would be larger than the heads.
- **A hearing** has a framing of its own: from behind the player's shoulder, with the player at
  the edge, all who judge from the front and as large as fits. It doesn't move when another speaks.
- **It can be turned off** in the [settings](settings.md) (Interface, "Close view in a talk"; on by
  default). Then the camera stays at the player's distance and swings 30° round them, as
  it did before. The player doesn't step up either.

The arithmetic is in `TalkFraming`, which knows no scene. To judge it again, as films (the
scenes `view`, `view_dwarf`, `view_elf`, `view_wall`, `view_corner`, `view_alley`, `view_prop`,
`view_moved`, `view_hearing` and `view_off`; and for the step `step`, `step_crate` and `step_closed`):

```sh
xvfb-run -a godot --path . --fixed-fps 30 --resolution 1280x720 \
    -s tools/render_gaze_look_test.gd -- --out DIR --only view --only step
```

![The camera of a talk: in the open, a dwarf with a tall elf, in a corner, between two houses, beside a quest card, and at a hearing](../images/talk_camera.jpg)

### The step up to the NPC

A talk can open from 2 m, too far for large faces. So **the player walks up to the NPC as the
camera eases in** (#329; the owner's decision of 2026-12-25).

- **To about 1.2 m**, from middle to middle, with the walk animation, and facing the NPC. From 2 m that
  takes under a second. Who stands nearer already, or less than 10 cm further, stays: nobody steps back.
- **Further apart when one is much taller.** Above 40 cm between their eyes the distance is that
  difference and 80 cm: 1.4 m for a dwarf with Elowen, 1.85 m for the tallest elf with Brannoc. Any nearer,
  the lower face has no place beside the panel, and both faces would be smaller, not larger.
- **How large the NPC's face is then**: 21 to 25% of the screen's height with up to 65 cm between their
  eyes, 19 to 22% with up to 80 cm, and 14% for the tallest human or elf with Brannoc, a metre apart.
- **Only where the player can walk**, in a straight line: up and down a step of 20 cm, but not onto a crate, off a
  ledge, into water deeper than the ankles, or into somebody. With something in the way they
  stop before it, or stay.
- **Nothing waits for it.** The panel is there at once. The camera goes at once to where it has to be
  when the player has arrived, so both are one movement. Closing the talk ends the step, and the
  player has the controls.
- **An NPC can ask for more room** (`Npc.get_talk_distance`): the [burning bush](npcs.md#the-burning-bush) for 2.7 m.
- **It belongs to the close view**: there is none with the setting off, nor at a hearing.

`TalkStep` decides where it goes, and the player walks.
