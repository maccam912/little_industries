extends RefCounted
## The in-game interface kit: palette, theme and small constructors for common controls.
## Sizes are in reference units (540 x 960 portrait).

const ENAMEL := Color("#263C3C")
const ENAMEL_LIGHT := Color("#354F4A")
const ENAMEL_DARK := Color("#1C2E2E")
const INK := Color("#182B2B")
const PAPER := Color("#F3E8CE")
const PAPER_DARK := Color("#E2D5B6")
const MUTED := Color("#CDD2BD")
const SPRUCE := Color("#537869")
const SAGE := Color("#9CB3A2")
const BRASS := Color("#F2BA72")
const CLAY := Color("#E69A81")
const RIVER := Color("#557E8B")
const TIMBER := Color("#B07745")
const LINE := Color("#739083")

const BODY_FONT = preload("res://assets/fonts/SourceSans3.ttf")
const HEAD_FONT = preload("res://assets/fonts/BarlowCondensed-Bold.ttf")
const ICON_DIR := "res://assets/ui/icons/"
## The OpenType "wght" axis tag. Godot ignores axis names given as strings here.
const WEIGHT_AXIS := 2003265652

const TAP := 60.0
const SMALL_TAP := 52.0

static var _theme: Theme
static var _body: FontVariation
static var _bold: FontVariation


static func body_font() -> Font:
	if _body == null:
		_body = FontVariation.new()
		_body.base_font = BODY_FONT
		_body.variation_opentype = {WEIGHT_AXIS: 500}
	return _body


static func bold_font() -> Font:
	if _bold == null:
		_bold = FontVariation.new()
		_bold.base_font = BODY_FONT
		_bold.variation_opentype = {WEIGHT_AXIS: 700}
	return _bold


static func icon(name: String) -> Texture2D:
	return load(ICON_DIR + name + ".svg")


static func box(color: Color, radius: int = 8, margin: float = 12.0, border: Color = Color.TRANSPARENT, border_width: int = 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(margin)
	if border_width > 0:
		style.border_color = border
		style.set_border_width_all(border_width)
	style.anti_aliasing = true
	return style


## Enamel with a thin rim and a darker lip along the bottom.
static func enamel(color: Color, padding: float, rim: Color = Color("#728579")) -> StyleBoxFlat:
	var style := box(color, 7, padding, rim, 1)
	style.shadow_color = Color(INK, 0.48)
	style.shadow_size = 3
	style.shadow_offset = Vector2(0, 3)
	return style


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = body_font()
	t.default_font_size = 19
	t.set_color("font_color", "Label", PAPER)

	var normal := box(Color("#42615A"), 6, 9.0, Color("#809589"), 1)
	normal.border_width_bottom = 3
	normal.content_margin_left = 14
	normal.content_margin_right = 14
	var hover := normal.duplicate()
	hover.bg_color = Color("#517367")
	hover.border_color = SAGE
	var pressed := normal.duplicate()
	pressed.bg_color = ENAMEL_DARK
	pressed.border_color = SAGE
	var disabled := normal.duplicate()
	disabled.bg_color = Color("#263B3B")
	disabled.border_color = Color("#3E5552")
	var focus := normal.duplicate()
	focus.draw_center = false
	focus.border_color = BRASS
	focus.set_border_width_all(2)
	for kind in ["Button", "OptionButton"]:
		t.set_stylebox("normal", kind, normal)
		t.set_stylebox("hover", kind, hover)
		t.set_stylebox("pressed", kind, pressed)
		t.set_stylebox("hover_pressed", kind, pressed)
		t.set_stylebox("disabled", kind, disabled)
		t.set_stylebox("focus", kind, focus)
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			t.set_color(state, kind, PAPER)
		t.set_color("font_disabled_color", kind, Color("#8FA096"))
		t.set_color("icon_normal_color", kind, PAPER)
		t.set_color("icon_hover_color", kind, PAPER)
		t.set_color("icon_pressed_color", kind, PAPER)
		t.set_color("icon_focus_color", kind, PAPER)
		t.set_color("icon_hover_pressed_color", kind, PAPER)
		t.set_color("icon_disabled_color", kind, Color("#8FA096"))
		t.set_constant("h_separation", kind, 8)
		t.set_constant("icon_max_width", kind, 28)

	t.set_type_variation("Primary", "Button")
	var primary := box(BRASS, 6, 10.0, Color("#BC8042"), 1)
	primary.border_width_bottom = 4
	primary.content_margin_left = 16
	primary.content_margin_right = 16
	var primary_hover := primary.duplicate()
	primary_hover.bg_color = Color("#FFD394")
	var primary_pressed := primary.duplicate()
	primary_pressed.bg_color = Color("#D6A166")
	primary_pressed.border_width_bottom = 1
	var primary_disabled := primary.duplicate()
	primary_disabled.bg_color = Color("#716958")
	primary_disabled.border_color = Color("#847862")
	t.set_stylebox("normal", "Primary", primary)
	t.set_stylebox("hover", "Primary", primary_hover)
	t.set_stylebox("pressed", "Primary", primary_pressed)
	t.set_stylebox("hover_pressed", "Primary", primary_pressed)
	t.set_stylebox("disabled", "Primary", primary_disabled)
	t.set_font("font", "Primary", bold_font())
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(state, "Primary", INK)
	t.set_color("font_disabled_color", "Primary", Color("#F3E8CE"))
	for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]:
		t.set_color(state, "Primary", INK)

	t.set_type_variation("Flat", "Button")
	var flat := box(Color(0, 0, 0, 0), 7, 8.0)
	var flat_hover := box(Color(1, 1, 1, 0.06), 7, 8.0)
	var flat_pressed := box(Color(0, 0, 0, 0.18), 7, 8.0)
	t.set_stylebox("normal", "Flat", flat)
	t.set_stylebox("hover", "Flat", flat_hover)
	t.set_stylebox("pressed", "Flat", flat_pressed)
	t.set_stylebox("hover_pressed", "Flat", flat_pressed)
	t.set_stylebox("disabled", "Flat", flat)

	t.set_type_variation("Tab", "Button")
	var tab := box(Color.TRANSPARENT, 4, 2.0)
	var tab_on := box(BRASS, 4, 2.0, TIMBER, 1)
	tab_on.border_width_bottom = 3
	t.set_stylebox("normal", "Tab", tab)
	t.set_stylebox("hover", "Tab", box(Color("#FFF6E0"), 4, 2.0))
	t.set_stylebox("pressed", "Tab", tab_on)
	t.set_stylebox("hover_pressed", "Tab", tab_on)
	t.set_font_size("font_size", "Tab", 17)
	t.set_font("font", "Tab", bold_font())
	t.set_constant("v_separation", "Tab", 0)
	t.set_constant("h_separation", "Tab", 0)
	for state in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color"]:
		t.set_color(state, "Tab", INK)
	for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color"]:
		t.set_color(state, "Tab", Color.WHITE)

	t.set_type_variation("Segment", "Button")
	var segment := box(Color(0, 0, 0, 0), 6, 6.0)
	var segment_on := box(BRASS, 6, 6.0)
	t.set_stylebox("normal", "Segment", segment)
	t.set_stylebox("hover", "Segment", flat_hover)
	t.set_stylebox("pressed", "Segment", segment_on)
	t.set_stylebox("hover_pressed", "Segment", segment_on)
	t.set_stylebox("disabled", "Segment", segment)
	t.set_font("font", "Segment", bold_font())
	t.set_color("font_pressed_color", "Segment", INK)
	t.set_color("font_hover_pressed_color", "Segment", INK)
	t.set_color("icon_pressed_color", "Segment", INK)
	t.set_color("icon_hover_pressed_color", "Segment", INK)

	t.set_type_variation("PaperButton", "Button")
	var paper_button := box(PAPER, 6, 8.0, Color("#CDBE9C"), 1)
	var paper_hover := paper_button.duplicate()
	paper_hover.bg_color = Color("#FFF6E0")
	var paper_pressed := paper_button.duplicate()
	paper_pressed.bg_color = PAPER_DARK
	t.set_stylebox("normal", "PaperButton", paper_button)
	t.set_stylebox("hover", "PaperButton", paper_hover)
	t.set_stylebox("pressed", "PaperButton", paper_pressed)
	t.set_stylebox("hover_pressed", "PaperButton", paper_pressed)
	t.set_stylebox("disabled", "PaperButton", paper_button)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "font_disabled_color"]:
		t.set_color(state, "PaperButton", INK)

	for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color", "icon_disabled_color"]:
		t.set_color(state, "PaperButton", INK)

	t.set_stylebox("panel", "PopupMenu", enamel(ENAMEL_DARK, 12.0, TIMBER))
	t.set_stylebox("hover", "PopupMenu", hover)
	t.set_constant("v_separation", "PopupMenu", 26)
	t.set_color("font_color", "PopupMenu", PAPER)
	t.set_color("font_hover_color", "PopupMenu", BRASS)
	t.set_color("font_disabled_color", "PopupMenu", SAGE)

	t.set_stylebox("panel", "PanelContainer", enamel(ENAMEL, 12.0))
	t.set_type_variation("Sheet", "PanelContainer")
	var sheet := enamel(ENAMEL, 13.0, TIMBER)
	sheet.border_width_top = 3
	sheet.shadow_color = Color(0, 0, 0, 0.35)
	sheet.shadow_size = 12
	t.set_stylebox("panel", "Sheet", sheet)
	t.set_type_variation("Bar", "PanelContainer")
	var bar := enamel(ENAMEL_DARK, 4.0, Color("#9C8B64"))
	bar.shadow_color = Color(0, 0, 0, 0.25)
	bar.shadow_size = 6
	t.set_stylebox("panel", "Bar", bar)
	t.set_type_variation("Card", "PanelContainer")
	t.set_stylebox("panel", "Card", box(ENAMEL_LIGHT, 5, 12.0))
	t.set_type_variation("Paper", "PanelContainer")
	var paper := box(PAPER, 4, 12.0, Color("#CAB992"), 1)
	paper.border_width_bottom = 3
	paper.shadow_color = Color(0, 0, 0, 0.22)
	paper.shadow_size = 4
	paper.shadow_offset = Vector2(0, 2)
	t.set_stylebox("panel", "Paper", paper)
	t.set_type_variation("Warn", "PanelContainer")
	t.set_stylebox("panel", "Warn", box(Color("#4A3A33"), 8, 10.0, CLAY, 1))
	t.set_type_variation("Good", "PanelContainer")
	t.set_stylebox("panel", "Good", box(Color("#2E4A40"), 8, 10.0, SPRUCE, 1))

	t.set_type_variation("Heading", "Label")
	t.set_font("font", "Heading", HEAD_FONT)
	t.set_font_size("font_size", "Heading", 30)
	t.set_type_variation("Title", "Label")
	t.set_font("font", "Title", HEAD_FONT)
	t.set_font_size("font_size", "Title", 23)
	t.set_type_variation("MutedLabel", "Label")
	t.set_color("font_color", "MutedLabel", MUTED)
	t.set_font_size("font_size", "MutedLabel", 16)
	t.set_type_variation("Ink", "Label")
	t.set_color("font_color", "Ink", INK)
	t.set_type_variation("InkMuted", "Label")
	t.set_color("font_color", "InkMuted", Color("#4C5951"))
	t.set_font_size("font_size", "InkMuted", 16)
	t.set_type_variation("InkTitle", "Label")
	t.set_color("font_color", "InkTitle", INK)
	t.set_font("font", "InkTitle", HEAD_FONT)
	t.set_font_size("font_size", "InkTitle", 23)
	t.set_type_variation("Strong", "Label")
	t.set_font("font", "Strong", bold_font())

	var track := box(Color("#1A2B2B"), 4, 0.0)
	var fill := box(SAGE, 4, 0.0)
	t.set_stylebox("background", "ProgressBar", track)
	t.set_stylebox("fill", "ProgressBar", fill)
	for pair in [["ProgressBrass", BRASS], ["ProgressClay", CLAY], ["ProgressSpruce", SPRUCE]]:
		t.set_type_variation(pair[0], "ProgressBar")
		t.set_stylebox("fill", pair[0], box(pair[1], 4, 0.0))
	t.set_type_variation("ProgressPaper", "ProgressBar")
	t.set_stylebox("background", "ProgressPaper", box(Color("#D9CBAA"), 4, 0.0))
	t.set_stylebox("fill", "ProgressPaper", box(SPRUCE, 4, 0.0))

	var grabber := box(Color("#8DA899"), 4, 0.0)
	t.set_stylebox("scroll", "VScrollBar", box(Color(0, 0, 0, 0), 4, 2.0))
	t.set_stylebox("grabber", "VScrollBar", grabber)
	t.set_stylebox("grabber_highlight", "VScrollBar", grabber)
	t.set_stylebox("grabber_pressed", "VScrollBar", box(SAGE, 4, 0.0))
	var separator := StyleBoxLine.new()
	separator.color = Color("#3E5755")
	separator.thickness = 1
	t.set_stylebox("separator", "HSeparator", separator)
	t.set_constant("separation", "HSeparator", 12)
	t.set_stylebox("normal", "LineEdit", box(ENAMEL_DARK, 5, 10.0, SAGE, 1))
	t.set_stylebox("focus", "LineEdit", focus)
	t.set_color("font_color", "LineEdit", PAPER)
	t.set_color("caret_color", "LineEdit", BRASS)
	t.set_stylebox("slider", "HSlider", box(INK, 3, 4))
	t.set_stylebox("grabber_area", "HSlider", box(BRASS, 3, 4))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(BRASS, 3, 4))
	t.set_stylebox("panel", "TooltipPanel", box(INK, 6, 8.0))
	t.set_color("font_color", "TooltipLabel", PAPER)
	_theme = t
	return t


# --- Constructors ------------------------------------------------------------------------------

static func label(text: String, variation: String = "", size: int = 0, wrap: bool = false) -> Label:
	var node := Label.new()
	node.text = text
	if variation != "":
		node.theme_type_variation = variation
	if size > 0:
		node.add_theme_font_size_override("font_size", size)
	if wrap:
		# A wrapping label takes the width its row offers; otherwise it shrinks to a sliver.
		node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		node.custom_minimum_size.x = 40
		node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return node


static func button(text: String, variation: String = "", icon_name: String = "", height: float = TAP) -> Button:
	var node := Button.new()
	node.text = text
	if variation != "":
		node.theme_type_variation = variation
	if icon_name != "":
		node.icon = icon(icon_name)
		node.expand_icon = false
	node.custom_minimum_size.y = height
	# In-game buttons stay out of keyboard focus so Space and the shortcuts reach the game.
	node.focus_mode = Control.FOCUS_NONE
	return node


static func icon_button(icon_name: String, tooltip: String, variation: String = "", size: float = TAP) -> Button:
	var node := button("", variation, icon_name, size)
	node.custom_minimum_size = Vector2(size, size)
	node.tooltip_text = tooltip
	node.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.expand_icon = true
	node.add_theme_constant_override("icon_max_width", int(size * 0.5))
	return node


static func hbox(separation: int = 8) -> HBoxContainer:
	var node := HBoxContainer.new()
	node.add_theme_constant_override("separation", separation)
	return node


static func vbox(separation: int = 8) -> VBoxContainer:
	var node := VBoxContainer.new()
	node.add_theme_constant_override("separation", separation)
	return node


static func panel(variation: String = "Card") -> PanelContainer:
	var node := PanelContainer.new()
	node.theme_type_variation = variation
	return node


static func spacer(width: float = 0.0) -> Control:
	var node := Control.new()
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node.custom_minimum_size.x = width
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


static func image(texture: Texture2D, size: Vector2) -> TextureRect:
	var node := TextureRect.new()
	node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	node.texture = texture
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	node.custom_minimum_size = size
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


static func icon_image(icon_name: String, size: float = 24.0, tint: Color = PAPER) -> TextureRect:
	var node := image(icon(icon_name), Vector2(size, size))
	node.modulate = tint
	return node


static func progress(value: float, variation: String = "", height: float = 8.0) -> ProgressBar:
	var node := ProgressBar.new()
	node.show_percentage = false
	node.min_value = 0.0
	node.max_value = 1.0
	node.value = value
	node.custom_minimum_size.y = height
	node.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if variation != "":
		node.theme_type_variation = variation
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


static func money(amount: int) -> String:
	var digits := str(absi(amount))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.substr(digits.length() - 3) + out
		digits = digits.substr(0, digits.length() - 3)
	return ("-$" if amount < 0 else "$") + digits + out


static func duration(seconds: float) -> String:
	var minutes := int(seconds / 60.0)
	return "%d h %02d min" % [minutes / 60, minutes % 60]


static func clock(seconds: float) -> String:
	var whole := maxi(ceili(seconds), 0)
	return "%d:%02d" % [whole / 60, whole % 60]


static func clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()
