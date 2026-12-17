extends RefCounted
## Shared look for every screen: a dark, slightly translucent military panel
## style with brass accents, plus small builder helpers.

const GAME_TITLE := "GARUDA STRIKE"
const GAME_SUBTITLE := "BATTLE FOR SENTOSA VALLEY"
const GOLD := Color(0.93, 0.76, 0.36)
const GOLD_DIM := Color(0.62, 0.5, 0.26)
const TEXT := Color(0.92, 0.9, 0.84)
const TEXT_DIM := Color(0.66, 0.66, 0.6)
const RED := Color(0.9, 0.26, 0.2)
const GREEN := Color(0.45, 0.85, 0.4)
const BLUE := Color(0.5, 0.72, 0.92)
const PANEL_BG := Color(0.055, 0.065, 0.055, 0.9)

static var _theme: Theme
static var _bold: FontVariation
static var _wide: FontVariation


static func bold_font() -> Font:
	if _bold == null:
		_bold = FontVariation.new()
		_bold.base_font = ThemeDB.fallback_font
		_bold.variation_embolden = 0.7
	return _bold


static func wide_font() -> Font:
	## Bold with letter spacing, for titles and headers.
	if _wide == null:
		_wide = FontVariation.new()
		_wide.base_font = ThemeDB.fallback_font
		_wide.variation_embolden = 0.9
		_wide.spacing_glyph = 3
	return _wide


static func box(bg: Color, border: Color = Color(0, 0, 0, 0), bw: int = 0, radius: int = 3, margin: float = 10.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = margin
	s.content_margin_right = margin
	s.content_margin_top = margin * 0.6
	s.content_margin_bottom = margin * 0.6
	s.anti_aliasing = true
	return s


static func get_theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = ThemeDB.fallback_font
	t.default_font_size = 18
	# labels
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.6))
	t.set_constant("shadow_offset_x", "Label", 1)
	t.set_constant("shadow_offset_y", "Label", 1)
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_constant("line_separation", "RichTextLabel", 4)
	t.set_font("bold_font", "RichTextLabel", bold_font())
	# panels
	var pb := box(PANEL_BG, Color(GOLD.r, GOLD.g, GOLD.b, 0.28), 1, 4, 16)
	t.set_stylebox("panel", "Panel", pb)
	t.set_stylebox("panel", "PanelContainer", pb)
	# buttons
	var bn := box(Color(0.12, 0.13, 0.11, 0.92), Color(1, 1, 1, 0.08), 1, 3, 14)
	var bh := box(Color(0.22, 0.2, 0.13, 0.95), Color(GOLD.r, GOLD.g, GOLD.b, 0.7), 1, 3, 14)
	var bp := box(Color(0.33, 0.27, 0.13, 0.95), GOLD, 1, 3, 14)
	var bd := box(Color(0.1, 0.1, 0.1, 0.6), Color(1, 1, 1, 0.04), 1, 3, 14)
	var bf := box(Color(0, 0, 0, 0), Color(GOLD.r, GOLD.g, GOLD.b, 0.9), 2, 3, 14)
	for k in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", k, bn)
		t.set_stylebox("hover", k, bh)
		t.set_stylebox("pressed", k, bp)
		t.set_stylebox("disabled", k, bd)
		t.set_stylebox("focus", k, bf)
		t.set_color("font_color", k, TEXT)
		t.set_color("font_hover_color", k, GOLD)
		t.set_color("font_pressed_color", k, Color(1, 0.95, 0.8))
		t.set_color("font_focus_color", k, GOLD)
		t.set_color("font_disabled_color", k, Color(0.5, 0.5, 0.47))
	# check boxes / sliders
	t.set_color("font_color", "CheckBox", TEXT)
	t.set_color("font_hover_color", "CheckBox", GOLD)
	t.set_stylebox("normal", "CheckBox", StyleBoxEmpty.new())
	t.set_stylebox("hover", "CheckBox", StyleBoxEmpty.new())
	t.set_stylebox("pressed", "CheckBox", StyleBoxEmpty.new())
	t.set_stylebox("focus", "CheckBox", StyleBoxEmpty.new())
	var sl := box(Color(1, 1, 1, 0.12), Color(0, 0, 0, 0), 0, 3, 0)
	sl.content_margin_top = 3
	sl.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", sl)
	var gr := box(Color(GOLD.r, GOLD.g, GOLD.b, 0.75), Color(0, 0, 0, 0), 0, 3, 0)
	t.set_stylebox("grabber_area", "HSlider", gr)
	t.set_stylebox("grabber_area_highlight", "HSlider", box(GOLD, Color(0, 0, 0, 0), 0, 3, 0))
	# progress bars
	t.set_stylebox("background", "ProgressBar", box(Color(0, 0, 0, 0.55), Color(1, 1, 1, 0.08), 1, 2, 0))
	t.set_stylebox("fill", "ProgressBar", box(GOLD, Color(0, 0, 0, 0), 0, 2, 0))
	t.set_color("font_color", "ProgressBar", TEXT)
	# tabs
	t.set_stylebox("panel", "TabContainer", box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 6))
	t.set_stylebox("tab_selected", "TabContainer", box(Color(0.22, 0.2, 0.13, 0.95), GOLD, 1, 3, 16))
	t.set_stylebox("tab_unselected", "TabContainer", box(Color(0.1, 0.11, 0.1, 0.85), Color(1, 1, 1, 0.06), 1, 3, 16))
	t.set_stylebox("tab_hovered", "TabContainer", box(Color(0.16, 0.16, 0.12, 0.9), Color(GOLD.r, GOLD.g, GOLD.b, 0.5), 1, 3, 16))
	t.set_color("font_selected_color", "TabContainer", GOLD)
	t.set_color("font_unselected_color", "TabContainer", TEXT_DIM)
	t.set_color("font_hovered_color", "TabContainer", TEXT)
	t.set_font_size("font_size", "TabContainer", 19)
	# scroll bars
	t.set_stylebox("scroll", "VScrollBar", box(Color(1, 1, 1, 0.05), Color(0, 0, 0, 0), 0, 3, 3))
	t.set_stylebox("grabber", "VScrollBar", box(Color(GOLD.r, GOLD.g, GOLD.b, 0.4), Color(0, 0, 0, 0), 0, 3, 3))
	t.set_stylebox("grabber_highlight", "VScrollBar", box(Color(GOLD.r, GOLD.g, GOLD.b, 0.7), Color(0, 0, 0, 0), 0, 3, 3))
	# option button popups
	t.set_stylebox("panel", "PopupMenu", box(Color(0.08, 0.09, 0.08, 0.97), Color(GOLD.r, GOLD.g, GOLD.b, 0.4), 1, 3, 8))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", GOLD)
	t.set_stylebox("hover", "PopupMenu", box(Color(0.22, 0.2, 0.13, 0.95), Color(0, 0, 0, 0), 0, 2, 8))
	t.set_stylebox("panel", "TooltipPanel", box(Color(0.05, 0.05, 0.05, 0.95), Color(GOLD.r, GOLD.g, GOLD.b, 0.5), 1, 3, 8))
	t.set_color("font_color", "TooltipLabel", TEXT)
	_theme = t
	return t


# ------------------------------------------------------------------ builders
static func label(text: String, size: int = 18, color: Color = TEXT, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if font:
		l.add_theme_font_override("font", font)
	return l


static func title(text: String, size: int = 30, color: Color = GOLD) -> Label:
	var l := label(text, size, color, wide_font())
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	return l


static func button(text: String, cb: Callable, min_w: float = 260.0, size: int = 19) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, 44)
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_font_override("font", bold_font())
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(func() -> void:
		Audio.play_ui("ui_click")
		cb.call())
	b.mouse_entered.connect(func() -> void: Audio.play_ui("ui_hover"))
	return b


static func panel(min_size: Vector2 = Vector2.ZERO) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = min_size
	return p


static func vbox(sep: int = 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func hbox(sep: int = 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func sep_line(color: Color = Color(GOLD.r, GOLD.g, GOLD.b, 0.3)) -> ColorRect:
	var c := ColorRect.new()
	c.color = color
	c.custom_minimum_size = Vector2(0, 1)
	return c


static func bar(fill: Color, h: float = 10.0) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(0, h)
	b.add_theme_stylebox_override("fill", box(fill, Color(0, 0, 0, 0), 0, 2, 0))
	return b


static func dim_backdrop(alpha: float = 0.55) -> ColorRect:
	var c := ColorRect.new()
	c.color = Color(0.0, 0.01, 0.0, alpha)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	return c


static func center(c: Control) -> Container:
	## Centre a panel on the screen; it shrinks to fit small screens.
	var cc := FitCenter.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.add_child(c)
	return cc


static func emblem(px: float) -> TextureRect:
	## The GARUDA STRIKE eagle emblem.
	var t := TextureRect.new()
	t.texture = load("res://assets/icons/emblem.png")
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(px, px)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


class FitCenter extends Container:
	## Like CenterContainer, but a child larger than the container is scaled
	## down to fit (phones with a large interface scale).
	const MARGIN := 10.0

	func _notification(what: int) -> void:
		if what != NOTIFICATION_SORT_CHILDREN:
			return
		for n in get_children():
			var c := n as Control
			if c == null or not c.visible or c.top_level:
				continue
			var want := c.get_combined_minimum_size()
			var avail := size - Vector2(MARGIN, MARGIN) * 2.0
			var k := 1.0
			if want.x > 1.0 and want.y > 1.0 and avail.x > 1.0 and avail.y > 1.0:
				k = clampf(minf(avail.x / want.x, avail.y / want.y), 0.35, 1.0)
			c.size = want
			c.scale = Vector2(k, k)
			c.position = ((size - want * k) * 0.5).floor()

	func _get_minimum_size() -> Vector2:
		return Vector2.ZERO
