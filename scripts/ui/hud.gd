class_name Hud
extends CanvasLayer
## The player's always-on HUD (scenes/ui/hud.tscn;
## design_system/components/Hud): the world prompt and the toasts. It never
## uses Window frames, and it keeps the centre third of the screen clear
## except for the world prompt.
##
## - The world prompt is one BvKeyhint centred below the middle of the
##   screen ("E  Talk"), with what it acts on in a small line under it
##   ("Marta Hollyhock").
## - The toasts are the BvToasts stack at the top right, on their own
##   canvas layer above the windows: "Item acquired" for what goes into the
##   pack ([method watch_inventory]), "Quest accepted", "Quest updated" and
##   "Quest completed" for the quest log ([method watch_quests]), where an
##   order of whoever keeps the law reads "By order of the village council" and
##   "Order fulfilled", and the
##   player's short messages ([method toast]).
## - The caption, at the bottom: what somebody calls out who is not in a talk
##   with the player ([method say]), with who it is. It needs no answer, and
##   shows whether the player looks at them or not.

## The toasts' eyebrows.
const ITEM_ACQUIRED := "Item acquired"
const QUEST_ACCEPTED := "Quest accepted"
const QUEST_UPDATED := "Quest updated"
const QUEST_COMPLETED := "Quest completed"
## For an order of whoever keeps the law (Quest.is_order).
const ORDER_FULFILLED := "Order fulfilled"
## How far below the middle of the screen the world prompt sits.
const PROMPT_BELOW_CENTRE := UiTokens.SPACE_7 * 2

## How many seconds a caption stays: at least, and for each letter.
const CAPTION_LEAST := 3.0
const CAPTION_A_LETTER := 0.06
## How wide the text of a caption is at most, and how far it stays from the bottom.
const CAPTION_WIDTH := 560
const CAPTION_ABOVE_BOTTOM := UiTokens.SPACE_7 * 2

## The world data, for item icons and quest objectives; the WorldData
## autoload when null at ready.
var world: Object

var _inventory: Inventory
var _quest_log: QuestLog
## Counts what was said, so that an older caption doesn't take away a newer one.
var _captions := 0

@onready var world_prompt: Control = %WorldPrompt
@onready var prompt_hint: BvKeyhint = %PromptHint
@onready var prompt_name: Label = %PromptName
@onready var toasts: BvToasts = %Toasts
@onready var caption: Control = %Caption
@onready var caption_name: Label = %CaptionName
@onready var caption_text: Label = %CaptionText


func _ready() -> void:
	if world == null:
		world = get_node_or_null("/root/WorldData")
	world_prompt.offset_top = PROMPT_BELOW_CENTRE
	world_prompt.offset_bottom = PROMPT_BELOW_CENTRE
	hide_prompt()
	caption.offset_top = -CAPTION_ABOVE_BOTTOM
	caption.offset_bottom = -CAPTION_ABOVE_BOTTOM
	caption_text.custom_minimum_size.x = CAPTION_WIDTH
	caption.hide()


## Shows the world prompt: [param key] and [param verb] ("E", "Talk"), and
## [param target] under them ("" for none).
func show_prompt(key: String, verb: String, target := "") -> void:
	if prompt_hint.keys != PackedStringArray([key]):
		prompt_hint.keys = PackedStringArray([key])
	prompt_hint.action = verb
	prompt_name.text = target
	prompt_name.visible = target != ""
	world_prompt.visible = true


func hide_prompt() -> void:
	world_prompt.visible = false


func is_prompt_visible() -> bool:
	return world_prompt.visible


## Shows that [param who] says [param text], for as long as it takes to read.
## Returns how many seconds that is.
func say(who: String, text: String) -> float:
	_captions += 1
	var mine := _captions
	caption_name.text = who
	caption_text.text = text
	caption.reset_size()
	caption.show()
	var stays := maxf(CAPTION_LEAST, CAPTION_A_LETTER * text.length())
	get_tree().create_timer(stays, false).timeout.connect(func() -> void:
		if mine == _captions:
			caption.hide())
	return stays


## Takes the caption away.
func hush() -> void:
	_captions += 1
	caption.hide()


## Shows a toast: [param eyebrow] says what happened, [param title] what it
## happened to, [param body] (one line, optional) what to do. [param kind]
## is BvToasts.KIND_WARNING or BvToasts.KIND_DANGER, or none. Terse and
## in-world: no exclamation marks, no emoji.
func toast(eyebrow: String, title: String, body := "", kind: StringName = &"") -> PanelContainer:
	return toasts.push(eyebrow, title, body, null, &"", kind)


## Shows an "Item acquired" toast for [param count] of [param item]: its
## tinted icon and its name in its rarity's colour.
func announce_item(item: Item, count := 1) -> PanelContainer:
	var icon: Texture2D = null
	var path := ItemVisuals.icon_path(item, world) if world != null else ""
	if path != "" and ResourceLoader.exists(path):
		icon = load(path)
	var card := toasts.push(ITEM_ACQUIRED, item.display_name, "× %d" % count if count > 1 else "",
			icon, ItemRarity.of(item))
	if icon != null:
		ItemVisuals.setup_icon(card.get_node(^"Row/Icon"), item, world)
	return card


## Toasts what goes into [param inventory] from now on (its added signal).
func watch_inventory(inventory: Inventory) -> void:
	if _inventory != null and _inventory.added.is_connected(announce_item):
		_inventory.added.disconnect(announce_item)
	_inventory = inventory
	if inventory != null:
		inventory.added.connect(announce_item)


## Toasts [param quest_log]'s quests being accepted, moving on and being
## completed, from now on.
func watch_quests(quest_log: QuestLog) -> void:
	if _quest_log != null:
		_quest_log.quest_accepted.disconnect(_on_quest_accepted)
		_quest_log.objective_done.disconnect(_on_objective_done)
		_quest_log.quest_completed.disconnect(_on_quest_completed)
	_quest_log = quest_log
	if quest_log != null:
		quest_log.quest_accepted.connect(_on_quest_accepted)
		quest_log.objective_done.connect(_on_objective_done)
		quest_log.quest_completed.connect(_on_quest_completed)


## The newest toast's text, [code]{"eyebrow", "title", "body"}[/code], or
## {} when no toast is up.
func last_toast() -> Dictionary:
	var shown := toasts.get_toasts()
	return toast_text(shown[0]) if not shown.is_empty() else {}


## [code]{"eyebrow", "title", "body"}[/code] of [param card], a toast.
static func toast_text(card: PanelContainer) -> Dictionary:
	var text := {}
	for part in ["Eyebrow", "Title", "Body"]:
		var label: Label = card.get_node("Row/Text/" + part)
		text[part.to_lower()] = label.text
	return text


func _on_quest_accepted(quest: Quest) -> void:
	if quest.is_order():
		toast("By order of %s" % quest.ordered_by, quest.title, "It is in your journal.", BvToasts.KIND_WARNING)
	else:
		toast(QUEST_ACCEPTED, quest.title)


func _on_objective_done(quest: Quest, index: int) -> void:
	var body := ""
	if world != null:
		body = "Done: " + Quest.objective_text(quest.objectives[index], world)
	toast(QUEST_UPDATED, quest.title, body)


func _on_quest_completed(quest: Quest) -> void:
	toast(ORDER_FULFILLED if quest.is_order() else QUEST_COMPLETED, quest.title)
