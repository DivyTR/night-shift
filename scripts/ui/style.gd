extends RefCounted
## Shared look for the in-game desktop and the SIEM app: colours, fonts, theme, and
## small widget helpers. Everything is static so any UI script can preload and use it.

const BG_DESKTOP_TOP := Color("0c1422")
const BG_DESKTOP_BOTTOM := Color("05080d")
const BG_WINDOW := Color("0d1117")
const BG_SURFACE := Color("161b22")
const BG_SURFACE_2 := Color("1c232c")
const BG_INPUT := Color("0a0e13")
const BORDER := Color("2a313b")
const TEXT := Color("d1d7e0")
const MUTED := Color("8b949e")
const FAINT := Color("5d6773")
const ACCENT := Color("3fb68b")
const ACCENT_DIM := Color("1f4a3b")
const BLUE := Color("79c0ff")
const AMBER := Color("e0a43a")
const RED := Color("e5534b")
const GOLD := Color("f2c94c")

const SEVERITY_COLORS := {"High": RED, "Medium": AMBER, "Low": BLUE, "Informational": MUTED}

static var _fonts := {}


static func font(name: String) -> Font:
	if not _fonts.has(name):
		var path: String = {
			"ui": "res://assets/fonts/Inter-Regular.ttf",
			"ui_bold": "res://assets/fonts/Inter-SemiBold.ttf",
			"mono": "res://assets/fonts/JetBrainsMonoNL-Regular.ttf",
			"mono_bold": "res://assets/fonts/JetBrainsMonoNL-Bold.ttf",
		}[name]
		_fonts[name] = load(path)
	return _fonts[name]


static func box(bg: Color, border := Color.TRANSPARENT, radius := 6, margin := 10, border_width := 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	if border.a > 0.0:
		sb.border_color = border
		sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(margin)
	return sb


static func make_theme() -> Theme:
	var th := Theme.new()
	th.default_font = font("ui")
	th.default_font_size = 14

	th.set_color("font_color", "Label", TEXT)
	th.set_color("default_color", "RichTextLabel", TEXT)
	th.set_font("normal_font", "RichTextLabel", font("ui"))
	th.set_font("bold_font", "RichTextLabel", font("ui_bold"))
	th.set_font("mono_font", "RichTextLabel", font("mono"))
	th.set_color("selection_color", "RichTextLabel", Color(ACCENT, 0.35))

	th.set_stylebox("panel", "PanelContainer", box(BG_SURFACE, BORDER, 6, 12))
	th.set_stylebox("panel", "Panel", box(BG_SURFACE, BORDER, 6, 0))

	# Buttons: quiet by default, accent on hover.
	th.set_stylebox("normal", "Button", box(BG_SURFACE_2, BORDER, 5, 8))
	th.set_stylebox("hover", "Button", box(Color("232c37"), ACCENT_DIM, 5, 8))
	th.set_stylebox("pressed", "Button", box(ACCENT_DIM, ACCENT, 5, 8))
	th.set_stylebox("disabled", "Button", box(Color("12171d"), Color("1d232b"), 5, 8))
	th.set_stylebox("focus", "Button", box(Color.TRANSPARENT, Color(ACCENT, 0.6), 5, 8))
	th.set_color("font_color", "Button", TEXT)
	th.set_color("font_hover_color", "Button", Color.WHITE)
	th.set_color("font_pressed_color", "Button", Color.WHITE)
	th.set_color("font_disabled_color", "Button", FAINT)

	var edit := box(BG_INPUT, BORDER, 5, 8)
	th.set_stylebox("normal", "TextEdit", edit)
	th.set_stylebox("normal", "CodeEdit", edit)
	var edit_focus := box(BG_INPUT, Color(ACCENT, 0.7), 5, 8)
	th.set_stylebox("focus", "TextEdit", edit_focus)
	th.set_stylebox("focus", "CodeEdit", edit_focus)
	th.set_color("font_color", "TextEdit", TEXT)
	th.set_color("font_color", "CodeEdit", TEXT)
	th.set_color("caret_color", "CodeEdit", ACCENT)
	th.set_color("selection_color", "CodeEdit", Color(ACCENT, 0.3))
	th.set_color("completion_background_color", "CodeEdit", BG_SURFACE_2)
	th.set_color("completion_selected_color", "CodeEdit", ACCENT_DIM)
	th.set_color("completion_existing_color", "CodeEdit", Color(ACCENT, 0.25))
	th.set_color("completion_font_color", "CodeEdit", TEXT)

	th.set_stylebox("panel", "Tree", box(BG_INPUT, BORDER, 5, 2))
	th.set_stylebox("focus", "Tree", StyleBoxEmpty.new())
	th.set_stylebox("selected", "Tree", box(ACCENT_DIM, Color.TRANSPARENT, 2, 2))
	th.set_stylebox("selected_focus", "Tree", box(ACCENT_DIM, ACCENT, 2, 2))
	# Row under the mouse: a faint lift, so text stays readable.
	th.set_stylebox("hovered", "Tree", box(Color(1, 1, 1, 0.04), Color.TRANSPARENT, 2, 2))
	th.set_stylebox("hovered_dimmed", "Tree", box(Color(1, 1, 1, 0.03), Color.TRANSPARENT, 2, 2))
	th.set_stylebox("hovered_selected", "Tree", box(ACCENT_DIM, Color.TRANSPARENT, 2, 2))
	th.set_stylebox("hovered_selected_focus", "Tree", box(ACCENT_DIM, ACCENT, 2, 2))
	th.set_stylebox("title_button_normal", "Tree", box(BG_SURFACE_2, Color.TRANSPARENT, 0, 6))
	th.set_stylebox("title_button_hover", "Tree", box(BG_SURFACE_2, Color.TRANSPARENT, 0, 6))
	th.set_stylebox("title_button_pressed", "Tree", box(BG_SURFACE_2, Color.TRANSPARENT, 0, 6))
	th.set_color("font_color", "Tree", TEXT)
	th.set_color("font_selected_color", "Tree", Color.WHITE)
	th.set_color("title_button_color", "Tree", MUTED)
	th.set_color("guide_color", "Tree", Color(BORDER, 0.6))
	th.set_constant("draw_guides", "Tree", 1)
	th.set_constant("v_separation", "Tree", 6)
	th.set_constant("h_separation", "Tree", 8)

	th.set_color("font_color", "CheckBox", TEXT)
	th.set_color("font_hover_color", "CheckBox", Color.WHITE)
	th.set_color("font_pressed_color", "CheckBox", Color.WHITE)
	th.set_stylebox("normal", "CheckBox", box(Color.TRANSPARENT, Color.TRANSPARENT, 4, 4))
	th.set_stylebox("hover", "CheckBox", box(BG_SURFACE_2, Color.TRANSPARENT, 4, 4))
	th.set_stylebox("pressed", "CheckBox", box(Color.TRANSPARENT, Color.TRANSPARENT, 4, 4))
	th.set_stylebox("hover_pressed", "CheckBox", box(BG_SURFACE_2, Color.TRANSPARENT, 4, 4))
	th.set_stylebox("focus", "CheckBox", StyleBoxEmpty.new())

	th.set_icon("radio_unchecked", "CheckBox", _radio_icon(false))
	th.set_icon("radio_checked", "CheckBox", _radio_icon(true))
	th.set_icon("unchecked", "CheckBox", _check_icon(false))
	th.set_icon("checked", "CheckBox", _check_icon(true))
	th.set_constant("h_separation", "CheckBox", 8)

	th.set_color("font_color", "TooltipLabel", TEXT)
	th.set_stylebox("panel", "TooltipPanel", box(BG_SURFACE_2, BORDER, 4, 6))
	return th


## Draws a radio-button icon (anti-aliased ring, filled dot when checked).
static func _radio_icon(checked: bool) -> ImageTexture:
	var size := 18
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := Vector2(size, size) / 2.0
	var ring := ACCENT if checked else MUTED
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
			var col := Color(0, 0, 0, 0)
			var ring_a := clampf(1.0 - absf(d - 7.0) / 1.0, 0.0, 1.0)
			if ring_a > 0.0:
				col = Color(ring, ring_a)
			if checked:
				var dot_a := clampf(4.0 - d + 0.5, 0.0, 1.0)
				if dot_a > 0.0:
					col = Color(ACCENT, maxf(dot_a, col.a))
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


## Draws a checkbox icon: a rounded square outline, filled with a tick when checked.
static func _check_icon(checked: bool) -> ImageTexture:
	var size := 18
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var lo := 2.0
	var hi := 16.0
	for y in size:
		for x in size:
			var p := Vector2(x + 0.5, y + 0.5)
			# Distance outside a rounded rectangle (radius 3) -> anti-aliased outline.
			var q := Vector2(maxf(absf(p.x - 9.0) - (7.0 - 3.0), 0.0), maxf(absf(p.y - 9.0) - (7.0 - 3.0), 0.0))
			var d := q.length() - 3.0
			var col := Color(0, 0, 0, 0)
			if checked:
				var fill_a := clampf(0.5 - d, 0.0, 1.0)
				col = Color(ACCENT, fill_a)
			else:
				var ring_a := clampf(1.0 - absf(d + 0.5) / 1.0, 0.0, 1.0)
				col = Color(MUTED, ring_a)
			img.set_pixel(x, y, col)
	if checked:
		# Tick: two strokes from (5,9) to (8,12) to (13,6).
		for i in 40:
			var t := i / 39.0
			for pt: Vector2 in [Vector2(5, 9).lerp(Vector2(8, 12), t), Vector2(8, 12).lerp(Vector2(13, 6), t)]:
				for dy in [-1, 0, 1]:
					for dx in [-1, 0, 1]:
						var px: int = int(pt.x) + dx
						var py: int = int(pt.y) + dy
						if px >= 0 and py >= 0 and px < size and py < size and absi(dx) + absi(dy) <= 1:
							img.set_pixel(px, py, Color("0d1117"))
	return ImageTexture.create_from_image(img)


# --- Widget helpers -----------------------------------------------------------------

static func label(text: String, size := 14, color := TEXT, bold := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if bold:
		l.add_theme_font_override("font", font("ui_bold"))
	return l


## Small caps-style section heading.
static func heading(text: String) -> Label:
	return label(text.to_upper(), 11, MUTED, true)


static func rich(bbcode := "", selectable := true) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.selection_enabled = selectable
	r.context_menu_enabled = selectable
	r.text = bbcode
	return r


## Rounded coloured tag, e.g. a severity or status.
static func pill(text: String, color: Color, filled := false) -> PanelContainer:
	var p := PanelContainer.new()
	var bg := Color(color, 0.85) if filled else Color(color, 0.14)
	p.add_theme_stylebox_override("panel", box(bg, Color(color, 0.55), 10, 0))
	var sb: StyleBoxFlat = p.get_theme_stylebox("panel")
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 1
	sb.content_margin_bottom = 2
	var l := label(text, 12, Color("0d1117") if filled else color, true)
	p.add_child(l)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return p


static func surface(margin := 12, bg := BG_SURFACE) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(bg, BORDER, 6, margin))
	return p


static func vbox(sep := 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func hbox(sep := 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


static func button(text: String, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	if primary:
		b.add_theme_stylebox_override("normal", box(ACCENT_DIM, ACCENT, 5, 8))
		b.add_theme_stylebox_override("hover", box(Color("27604c"), ACCENT, 5, 8))
	return b


static func esc(s: Variant) -> String:
	return str(s).replace("[", "[lb]")


static func hex(c: Color) -> String:
	return c.to_html(false)


## "2026-12-10T02:14:37Z" -> "10 Dec 02:14:37"
static func short_time(iso: String) -> String:
	if iso.length() < 19:
		return iso
	var months := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	var m := iso.substr(5, 2).to_int()
	return "%d %s %s" % [iso.substr(8, 2).to_int(), months[clampi(m - 1, 0, 11)], iso.substr(11, 8)]
