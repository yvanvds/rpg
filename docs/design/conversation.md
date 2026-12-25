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
  (typing does not walk), the mouse is freed, the camera swings 30° round the
  player so the NPC is in view, and the game clock is paused (see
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
