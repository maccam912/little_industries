extends VBoxContainer
## A panel inside the sheet. It builds its controls once, updates their values a few times
## a second, and rebuilds only when what it lists changes, so buttons never vanish mid-tap.

const UI = preload("res://scripts/ui/ui.gd")
const Sim = preload("res://scripts/sim/sim.gd")
const Advisor = preload("res://scripts/sim/advisor.gd")
const Bank = preload("res://scripts/game/sprite_bank.gd")

var game: Control
var sim: Sim
var _signature := ""


func _init(owner: Control) -> void:
	game = owner
	sim = owner.sim
	add_theme_constant_override("separation", 10)


func _ready() -> void:
	_rebuild()


## A string that changes whenever the panel's structure should change.
func signature() -> String:
	return ""


func build() -> void:
	pass


func update() -> void:
	pass


func refresh() -> void:
	if signature() != _signature:
		_rebuild()
	else:
		update()


func _rebuild() -> void:
	_signature = signature()
	UI.clear(self)
	build()
	_pass_pointer(self)
	update()


## Let touches travel up to the sheet's scroll container, so a finger can scroll the
## panel from anywhere on it, buttons and cards included.
static func _pass_pointer(node: Node) -> void:
	for child in node.get_children():
		if child is Control and child.mouse_filter == Control.MOUSE_FILTER_STOP:
			child.mouse_filter = Control.MOUSE_FILTER_PASS
		_pass_pointer(child)


func section(title: String, note: String = "") -> void:
	var head := UI.vbox(2)
	head.add_child(UI.label(title, "Title", 22))
	if note != "":
		head.add_child(UI.label(note, "MutedLabel", 16, true))
	add_child(head)


func thumbnail(sprite_name: String, frame: int, box_size: Vector2) -> TextureRect:
	return UI.image(Bank.atlas(sprite_name, frame), box_size)


func item_chip(item: String, text: String, ink: bool = false) -> HBoxContainer:
	var row := UI.hbox(4)
	row.add_child(UI.image(Bank.icon(item), Vector2(26, 26)))
	row.add_child(UI.label(text, "Ink" if ink else "", 17))
	return row


## A row of item icons with counts, such as building materials.
func materials_row(materials: Dictionary, have: Dictionary = {}, ink: bool = false) -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 12)
	for item in materials:
		var text := str(materials[item])
		if not have.is_empty():
			text = "%d/%d" % [mini(have.get(item, 0), materials[item]), materials[item]]
		flow.add_child(item_chip(item, text, ink))
	return flow


func tone_style(tone: int) -> String:
	match tone:
		Advisor.Tone.WARN:
			return "Warn"
		Advisor.Tone.GOOD:
			return "Good"
	return "Card"


func status_card(info: Dictionary) -> PanelContainer:
	var card := UI.panel(tone_style(info["tone"]))
	var box := UI.vbox(4)
	var head := UI.hbox(8)
	if info["tone"] == Advisor.Tone.WARN:
		head.add_child(UI.icon_image("warning", 22, UI.CLAY))
	var headline := UI.label(info["headline"], "Strong", 19, true)
	headline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(headline)
	box.add_child(head)
	if info.get("cause", "") != "":
		box.add_child(UI.label(info["cause"], "", 17, true))
	if info.get("action", "") != "":
		var action := UI.label(info["action"], "", 17, true)
		action.add_theme_color_override("font_color", UI.BRASS)
		box.add_child(action)
	card.add_child(box)
	return card
