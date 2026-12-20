extends RefCounted
## Shared look for the in-game desktop and the SIEM app: colours, fonts, theme, and
## small widget helpers. Everything is static so any UI script can preload and use it.

# --- Palette -------------------------------------------------------------------------
# Two worlds, two palettes. The screens (workstation, Nightjar SIEM, Mail, Chat) are cool,
# quiet ink-blue neutrals where colour only ever carries meaning: severity, success,
# danger. The physical world (title, office, the rota and Morgan's paperwork) is
# "sodium and ink": night blue, the amber of street lamps, warm paper and stamp ink.

# Screens: neutrals, tinted towards ink blue rather than plain grey.
const BG_DESKTOP_TOP := Color("0c111d")
const BG_DESKTOP_BOTTOM := Color("06080d")
const BG_WINDOW := Color("0f121a")
const BG_SURFACE := Color("161a25")
const BG_SURFACE_2 := Color("1d2231")
const BG_HOVER := Color("242a3b")
const BG_SELECT := Color("283048")
const BG_INPUT := Color("0b0e15")
const BORDER := Color("262c3b")
const BORDER_STRONG := Color("39415a")
const TEXT := Color("e3e5ea")
const MUTED := Color("a3aab8")
const FAINT := Color("7a8294")  ## Still 4.5:1 on the surface colour.
const PRIMARY := Color("e3e5ea")  ## Primary buttons are light, not a brand colour.
const ON_PRIMARY := Color("10131b")
# Screens: meaning.
const OK := Color("56b17f")
const OK_DIM := Color("1d3a2c")
const RED := Color("e5534b")
const AMBER := Color("e8903f")  ## Warnings and Medium severity (orange, kept apart from sodium).
const BLUE := Color("7ea8e3")
const GOLD := Color("f0c75e")  ## Stars only.
## Legacy names: "accent" now means success/positive.
const ACCENT := OK
const ACCENT_DIM := OK_DIM

const SEVERITY_COLORS := {"High": RED, "Medium": AMBER, "Low": BLUE, "Informational": MUTED}

# The physical world.
const NIGHT := Color("0b1020")
const NIGHT_2 := Color("131a31")
const SODIUM := Color("f3ac3f")
const SODIUM_DIM := Color("6e4b1c")
const PAPER := Color("eee7d5")
const PAPER_2 := Color("e2d8c1")
const PAPER_LINE := Color("cbbfa4")
const INK := Color("24262e")
const INK_SOFT := Color("5f5c56")
const PENCIL := Color("958f81")
const STAMP_RED := Color("c0392b")
const STAMP_GREEN := Color("2f7a4c")
const HIGHLIGHTER := Color(1.0, 0.84, 0.28, 0.6)

const RADIUS := 3

# Query syntax colours: muted, so data stays the loudest thing on screen.
const CODE_KEYWORD := Color("d9b36c")
const CODE_STRING := Color("a3c98f")
const CODE_NUMBER := Color("e39f6e")

# --- Type ------------------------------------------------------------------------------
# Atkinson Hyperlegible Next and Mono (Braille Institute, SIL OFL): drawn so that look-alike
# characters (0/O, 1/l/I, B/8) stay distinct, which matters when you read IPs and IDs all
# night. Inter is only a fallback for symbols Atkinson lacks (stars, ticks, arrows).
const FONT_FILES := {
	"ui": "res://assets/fonts/AtkinsonHyperlegibleNext-Regular.ttf",
	"ui_medium": "res://assets/fonts/AtkinsonHyperlegibleNext-Medium.ttf",
	"ui_bold": "res://assets/fonts/AtkinsonHyperlegibleNext-Bold.ttf",
	"ui_heavy": "res://assets/fonts/AtkinsonHyperlegibleNext-ExtraBold.ttf",
	"ui_italic": "res://assets/fonts/AtkinsonHyperlegibleNext-Italic.ttf",
	"mono": "res://assets/fonts/AtkinsonHyperlegibleMono-Regular.ttf",
	"mono_bold": "res://assets/fonts/AtkinsonHyperlegibleMono-Bold.ttf",
}
const MONO_PATH := "res://assets/fonts/AtkinsonHyperlegibleMono-Regular.ttf"
const SYMBOL_FALLBACK := "res://assets/fonts/Inter-Regular.ttf"

static var _fonts := {}


## Fonts by role. "label" is the medium weight with a little tracking, for small
## upper-case labels.
static func font(name: String) -> Font:
	if not _fonts.has(name):
		if name == "label":
			var v := FontVariation.new()
			v.base_font = font("ui_medium")
			v.spacing_glyph = 1
			_fonts[name] = v
		else:
			var f: FontFile = load(FONT_FILES[name])
			if f.fallbacks.is_empty():
				f.fallbacks = [load(SYMBOL_FALLBACK)]
			_fonts[name] = f
	return _fonts[name]


## BBCode to set text in the mono face, e.g. mono("ALR-10442").
static func mono(text: String, size := 0) -> String:
	font("mono")  # Make sure the cached font has its symbol fallback.
	var inner := text if size <= 0 else "[font_size=%d]%s[/font_size]" % [size, text]
	return "[font=%s]%s[/font]" % [MONO_PATH, inner]


## Scrollbars on paper and cork: the screen theme's pale grabber can't be seen there, and a
## form that scrolls must show that it does.
static func ink_scrollbar(scroll: ScrollContainer) -> void:
	var bar := scroll.get_v_scroll_bar()
	# A scrollbar is as wide as its styleboxes' content margins: 3 px each side = 6 px.
	var grab := box(Color(INK, 0.42), Color.TRANSPARENT, 3, 3)
	var hot := box(Color(INK, 0.62), Color.TRANSPARENT, 3, 3)
	bar.add_theme_stylebox_override("grabber", grab)
	bar.add_theme_stylebox_override("grabber_highlight", hot)
	bar.add_theme_stylebox_override("grabber_pressed", hot)
	bar.add_theme_stylebox_override("scroll", box(Color(INK, 0.08), Color.TRANSPARENT, 3, 3))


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
	th.set_font("italics_font", "RichTextLabel", font("ui_italic"))
	th.set_font("mono_font", "RichTextLabel", font("mono"))
	th.set_color("selection_color", "RichTextLabel", Color(BLUE, 0.35))
	th.set_constant("line_separation", "RichTextLabel", 3)

	th.set_stylebox("panel", "PanelContainer", box(BG_SURFACE, Color.TRANSPARENT, RADIUS + 1, 12))
	th.set_stylebox("panel", "Panel", box(BG_SURFACE, Color.TRANSPARENT, RADIUS + 1, 0))

	# Buttons: quiet secondary buttons; primary ones are light (see button()).
	th.set_stylebox("normal", "Button", box(BG_SURFACE_2, BORDER, RADIUS, 8))
	th.set_stylebox("hover", "Button", box(BG_HOVER, BORDER_STRONG, RADIUS, 8))
	th.set_stylebox("pressed", "Button", box(BG_SELECT, BORDER_STRONG, RADIUS, 8))
	th.set_stylebox("disabled", "Button", box(Color(BG_SURFACE_2, 0.5), Color(BORDER, 0.5), RADIUS, 8))
	th.set_stylebox("focus", "Button", box(Color.TRANSPARENT, Color(TEXT, 0.5), RADIUS, 8))
	th.set_color("font_color", "Button", TEXT)
	th.set_color("font_hover_color", "Button", Color.WHITE)
	th.set_color("font_pressed_color", "Button", Color.WHITE)
	th.set_color("font_disabled_color", "Button", FAINT)
	th.set_font("font", "Button", font("ui_medium"))

	var edit := box(BG_INPUT, BORDER, RADIUS, 8)
	th.set_stylebox("normal", "TextEdit", edit)
	th.set_stylebox("normal", "CodeEdit", edit)
	th.set_stylebox("normal", "LineEdit", edit)
	var edit_focus := box(BG_INPUT, BORDER_STRONG, RADIUS, 8)
	edit_focus.border_color = Color(TEXT, 0.55)
	th.set_stylebox("focus", "TextEdit", edit_focus)
	th.set_stylebox("focus", "CodeEdit", edit_focus)
	th.set_stylebox("focus", "LineEdit", edit_focus)
	for t: String in ["TextEdit", "CodeEdit", "LineEdit"]:
		th.set_color("font_color", t, TEXT)
		th.set_color("font_placeholder_color", t, FAINT)
		th.set_color("caret_color", t, TEXT)
		th.set_color("selection_color", t, Color(BLUE, 0.3))
	th.set_color("completion_background_color", "CodeEdit", BG_SURFACE_2)
	th.set_color("completion_selected_color", "CodeEdit", BG_SELECT)
	th.set_color("completion_existing_color", "CodeEdit", Color(BLUE, 0.25))
	th.set_color("completion_font_color", "CodeEdit", TEXT)

	th.set_stylebox("panel", "Tree", box(BG_INPUT, BORDER, RADIUS, 2))
	th.set_stylebox("focus", "Tree", StyleBoxEmpty.new())
	var sel := box(BG_SELECT, Color.TRANSPARENT, 0, 2)
	var sel_focus := box(BG_SELECT, Color.TRANSPARENT, 0, 2)
	sel_focus.border_color = TEXT
	sel_focus.border_width_left = 2
	th.set_stylebox("selected", "Tree", sel)
	th.set_stylebox("selected_focus", "Tree", sel_focus)
	# Row under the mouse: a faint lift, so text stays readable.
	th.set_stylebox("hovered", "Tree", box(Color(1, 1, 1, 0.035), Color.TRANSPARENT, 0, 2))
	th.set_stylebox("hovered_dimmed", "Tree", box(Color(1, 1, 1, 0.025), Color.TRANSPARENT, 0, 2))
	th.set_stylebox("hovered_selected", "Tree", sel)
	th.set_stylebox("hovered_selected_focus", "Tree", sel_focus)
	var head := box(BG_SURFACE, Color.TRANSPARENT, 0, 6)
	head.border_color = BORDER
	head.border_width_bottom = 1
	for st: String in ["title_button_normal", "title_button_hover", "title_button_pressed"]:
		th.set_stylebox(st, "Tree", head)
	th.set_color("font_color", "Tree", TEXT)
	th.set_color("font_selected_color", "Tree", Color.WHITE)
	th.set_color("title_button_color", "Tree", MUTED)
	th.set_font("title_button_font", "Tree", font("label"))
	th.set_font_size("title_button_font_size", "Tree", 11)
	th.set_color("guide_color", "Tree", Color(BORDER, 0.7))
	th.set_constant("draw_guides", "Tree", 1)
	th.set_constant("v_separation", "Tree", 6)
	th.set_constant("h_separation", "Tree", 8)

	th.set_color("font_color", "CheckBox", TEXT)
	th.set_color("font_hover_color", "CheckBox", Color.WHITE)
	th.set_color("font_pressed_color", "CheckBox", Color.WHITE)
	th.set_color("font_disabled_color", "CheckBox", FAINT)
	th.set_stylebox("normal", "CheckBox", box(Color.TRANSPARENT, Color.TRANSPARENT, RADIUS, 4))
	th.set_stylebox("hover", "CheckBox", box(BG_SURFACE_2, Color.TRANSPARENT, RADIUS, 4))
	th.set_stylebox("pressed", "CheckBox", box(Color.TRANSPARENT, Color.TRANSPARENT, RADIUS, 4))
	th.set_stylebox("hover_pressed", "CheckBox", box(BG_SURFACE_2, Color.TRANSPARENT, RADIUS, 4))
	th.set_stylebox("disabled", "CheckBox", box(Color.TRANSPARENT, Color.TRANSPARENT, RADIUS, 4))
	th.set_stylebox("focus", "CheckBox", StyleBoxEmpty.new())

	th.set_icon("radio_unchecked", "CheckBox", _radio_icon(false))
	th.set_icon("radio_checked", "CheckBox", _radio_icon(true))
	th.set_icon("unchecked", "CheckBox", _check_icon(false))
	th.set_icon("checked", "CheckBox", _check_icon(true))
	th.set_constant("h_separation", "CheckBox", 8)

	var track := box(BG_INPUT, BORDER, 3, 0)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	th.set_stylebox("slider", "HSlider", track)
	th.set_stylebox("grabber_area", "HSlider", box(MUTED, Color.TRANSPARENT, 3, 0))
	th.set_stylebox("grabber_area_highlight", "HSlider", box(TEXT, Color.TRANSPARENT, 3, 0))
	th.set_icon("grabber", "HSlider", _knob(TEXT))
	th.set_icon("grabber_highlight", "HSlider", _knob(Color.WHITE))
	th.set_stylebox("separator", "HSeparator", _line(BORDER))
	th.set_stylebox("separator", "VSeparator", _line(BORDER))
	# Menus (query history and the like).
	th.set_stylebox("panel", "PopupMenu", box(BG_SURFACE_2, BORDER_STRONG, RADIUS, 6))
	th.set_stylebox("hover", "PopupMenu", box(BG_SELECT, Color.TRANSPARENT, 2, 4))
	th.set_color("font_color", "PopupMenu", TEXT)
	th.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	th.set_color("font_disabled_color", "PopupMenu", FAINT)
	th.set_font("font", "PopupMenu", font("mono"))
	th.set_font_size("font_size", "PopupMenu", 13)
	th.set_constant("v_separation", "PopupMenu", 8)
	th.set_color("font_color", "MenuButton", TEXT)
	th.set_color("font_hover_color", "MenuButton", Color.WHITE)
	th.set_color("font_color", "TooltipLabel", TEXT)
	th.set_stylebox("panel", "TooltipPanel", box(BG_SURFACE_2, BORDER_STRONG, RADIUS, 6))
	var grabber := box(Color(TEXT, 0.18), Color.TRANSPARENT, 3, 0)
	for sb_name: String in ["grabber", "grabber_highlight", "grabber_pressed"]:
		th.set_stylebox(sb_name, "VScrollBar", grabber)
		th.set_stylebox(sb_name, "HScrollBar", grabber)
	th.set_stylebox("scroll", "VScrollBar", box(Color.TRANSPARENT, Color.TRANSPARENT, 0, 2))
	th.set_stylebox("scroll", "HScrollBar", box(Color.TRANSPARENT, Color.TRANSPARENT, 0, 2))
	return th


static func _line(c: Color) -> StyleBoxLine:
	var l := StyleBoxLine.new()
	l.color = c
	l.thickness = 1
	return l


## A round slider knob.
static func _knob(c: Color) -> ImageTexture:
	var size := 16
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(Vector2(8, 8))
			img.set_pixel(x, y, Color(c, clampf(7.0 - d, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


## Draws a radio-button icon (anti-aliased ring, filled dot when checked).
static func _radio_icon(checked: bool) -> ImageTexture:
	var size := 18
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := Vector2(size, size) / 2.0
	var ring := TEXT if checked else MUTED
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
					col = Color(TEXT, maxf(dot_a, col.a))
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
				col = Color(PRIMARY, fill_a)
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
							img.set_pixel(px, py, ON_PRIMARY)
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


## Small upper-case section label, slightly tracked.
static func heading(text: String, color := MUTED) -> Label:
	var l := label(text.to_upper(), 11, color)
	l.add_theme_font_override("font", font("label"))
	return l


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


## A small tag, e.g. a severity or status: tinted, square-ish, no outline.
static func pill(text: String, color: Color, filled := false) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := box(Color(color, 0.9) if filled else Color(color, 0.15), Color.TRANSPARENT, 2, 0)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 1
	sb.content_margin_bottom = 2
	p.add_theme_stylebox_override("panel", sb)
	var l := label(text, 12, ON_PRIMARY if filled else color.lightened(0.15))
	l.add_theme_font_override("font", font("ui_bold"))
	p.add_child(l)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return p


static func surface(margin := 12, bg := BG_SURFACE) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(bg, Color.TRANSPARENT, RADIUS + 1, margin))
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


## A button. Primary buttons are light with dark text: one per view, for the main action.
static func button(text: String, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	if primary:
		b.add_theme_stylebox_override("normal", box(PRIMARY, Color.TRANSPARENT, RADIUS, 8))
		b.add_theme_stylebox_override("hover", box(Color.WHITE, Color.TRANSPARENT, RADIUS, 8))
		b.add_theme_stylebox_override("pressed", box(MUTED, Color.TRANSPARENT, RADIUS, 8))
		b.add_theme_stylebox_override("disabled", box(Color(PRIMARY, 0.25), Color.TRANSPARENT, RADIUS, 8))
		for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(c, ON_PRIMARY)
		b.add_theme_color_override("font_disabled_color", Color(ON_PRIMARY, 0.6))
		b.add_theme_font_override("font", font("ui_bold"))
	return b


## A button on paper (the physical-world screens): ink on paper, sodium when it matters.
static func paper_button(text: String, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	var bg := SODIUM if primary else Color(INK, 0.0)
	b.add_theme_stylebox_override("normal", box(bg, INK if not primary else Color.TRANSPARENT, 2, 10, 2))
	b.add_theme_stylebox_override("hover", box(SODIUM.lightened(0.15) if primary else Color(INK, 0.08), INK if not primary else Color.TRANSPARENT, 2, 10, 2))
	b.add_theme_stylebox_override("pressed", box(SODIUM.darkened(0.15) if primary else Color(INK, 0.15), INK if not primary else Color.TRANSPARENT, 2, 10, 2))
	b.add_theme_stylebox_override("disabled", box(Color(INK, 0.06), Color(INK, 0.25), 2, 10, 2))
	for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, NIGHT if primary else INK)
	b.add_theme_color_override("font_disabled_color", PENCIL)
	b.add_theme_font_override("font", font("ui_bold"))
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


# --- Paper (the rota, Morgan's review) --------------------------------------------------

## A sheet of paper with a soft shadow, as if pinned to the wall.
static func paper_sheet(margin := 30) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := box(PAPER, Color.TRANSPARENT, 2, margin)
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 22
	sb.shadow_offset = Vector2(0, 8)
	p.add_theme_stylebox_override("panel", sb)
	return p


## Small tracked capitals for printed form labels.
static func form_label(text: String, color := PENCIL) -> Label:
	var l := label(text.to_upper(), 11, color)
	l.add_theme_font_override("font", font("label"))
	return l


## Text on paper.
static func ink(text: String, size := 15, color := INK, face := "ui") -> Label:
	var l := label(text, size, color)
	l.add_theme_font_override("font", font(face))
	return l


## A printed form field: label above, value on a ruled line.
static func form_field(title: String, value: String, min_width := 120.0, value_color := INK) -> Control:
	var v := vbox(2)
	v.custom_minimum_size = Vector2(min_width, 0)
	v.add_child(form_label(title))
	var line := PanelContainer.new()
	var sb := box(Color.TRANSPARENT, Color.TRANSPARENT, 0, 0)
	sb.border_color = INK_SOFT
	sb.border_width_bottom = 1
	sb.content_margin_bottom = 3
	line.add_theme_stylebox_override("panel", sb)
	line.add_child(ink(value, 16, value_color, "mono"))
	v.add_child(line)
	return v


## The company letterhead: a monogram block, the name, the department, a form number.
static func letterhead(form_no: String) -> Control:
	var h := hbox(10)
	var mark := PanelContainer.new()
	mark.add_theme_stylebox_override("panel", box(INK, Color.TRANSPARENT, 1, 5))
	var m := label("H&R", 13, PAPER)
	m.add_theme_font_override("font", font("ui_heavy"))
	mark.add_child(m)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(mark)
	var names := vbox(0)
	names.add_child(ink("HALDEN & ROWE", 13, INK, "ui_heavy"))
	names.add_child(ink("Security Operations Centre", 12, INK_SOFT))
	h.add_child(names)
	h.add_child(spacer())
	var f := ink(form_no, 11, PENCIL, "mono")
	f.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(f)
	return h


## A horizontal rule on paper.
static func rule(color := PAPER_LINE, thickness := 1) -> Control:
	var r := ColorRect.new()
	r.color = color
	r.custom_minimum_size = Vector2(0, thickness)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
