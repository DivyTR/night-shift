extends ColorRect
## Pop-up card for an incident entity (account, host, IP). Lets the player copy the value
## or insert it into the query box; only Guided mode offers a ready-made lookup query.

const Style := preload("res://scripts/ui/style.gd")

signal insert_requested(text: String)
signal lookup_requested(query: String)
signal intel_requested(value: String)
signal copied(text: String)

const ABOUT := {
	"Account": "A user identity, written as a user principal name (name@domain).",
	"Host": "A device, identified by its name.",
	"IP": "A network address involved in the alert.",
	"Inbox rule": "A mailbox rule that automatically moves, deletes or forwards mail. This is its name.",
	"Mailbox": "A mailbox, here a shared one that several people can open.",
	"Process": "A program that ran on a device, by its file name.",
}

var _type: Label
var _value: RichTextLabel
var _about: Label
var _lookup: Button
var _intel: Button
var intel_available := false
var _entity: Dictionary = {}


func setup() -> void:
	color = Color(0, 0, 0, 0.45)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			visible = false)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var card := Style.surface(18)
	card.custom_minimum_size = Vector2(460, 0)
	center.add_child(card)
	var v := Style.vbox(10)
	card.add_child(v)
	var top := Style.hbox(8)
	_type = Style.label("", 12, Style.MUTED, true)
	top.add_child(_type)
	top.add_child(Style.spacer())
	var x := Style.button("×")
	x.pressed.connect(func() -> void: visible = false)
	top.add_child(x)
	v.add_child(top)
	_value = Style.rich()
	v.add_child(_value)
	_about = Style.label("", 13, Style.MUTED)
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_about)
	var buttons := Style.hbox(8)
	var copy := Style.button("Copy value")
	copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(str(_entity.value))
		copied.emit(str(_entity.value))
		visible = false)
	buttons.add_child(copy)
	var insert := Style.button("Insert into query", true)
	insert.tooltip_text = "Switch to Logs and insert the value, in quotes, where the cursor is."
	insert.pressed.connect(func() -> void:
		visible = false
		insert_requested.emit("\"%s\"" % _entity.value))
	buttons.add_child(insert)
	_lookup = Style.button("Run suggested lookup")
	_lookup.tooltip_text = "Guided mode only"
	_lookup.pressed.connect(func() -> void:
		visible = false
		lookup_requested.emit(str(_entity.get("query", ""))))
	buttons.add_child(_lookup)
	_intel = Style.button("Look up in threat intel")
	_intel.pressed.connect(func() -> void:
		visible = false
		intel_requested.emit(str(_entity.value)))
	buttons.add_child(_intel)
	v.add_child(buttons)


func open(entity: Dictionary, guided: bool) -> void:
	_entity = entity
	_type.text = str(entity.type).to_upper() + " ENTITY"
	_value.text = Style.mono(Style.esc(entity.value), 18)
	_about.text = ABOUT.get(entity.type, "")
	_lookup.visible = guided and entity.has("query")
	_intel.visible = intel_available
	visible = true
