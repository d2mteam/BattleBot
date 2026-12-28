class_name UiStyle
extends RefCounted

## Màu, font, nút và biểu tượng dùng chung cho màn hình xưởng và màn hình đấu.
## Muốn đổi diện mạo cả game thì sửa ở đây.

const YELLOW := Color("FFC233") # điểm, thứ đang chọn, hành động chính
const BLUE := Color("3D7BFF") # phe người chơi
const RED := Color("E5484D") # đối thủ, nguy hiểm, lỗi
const INK := Color("131827")
const TEXT := Color("F5F7FC")
const DIM := Color("B7C1D9")
const CARD := Color("303B58")
const SOLID := Color("1D2438")

const ICON_PATH := "res://assets/ui/icons/%s.svg"
const ICON_BASE := 48.0
const TITLE_FONT := "res://assets/ui/fonts/PaytoneOne-Regular.ttf"
const BODY_FONT := "res://assets/ui/fonts/Nunito-Variable.ttf"

static var _theme: Theme
static var _icons := {}


# --- Font và biểu tượng ---

static func title_font() -> Font:
	var font := FontVariation.new()
	font.base_font = _font_file(TITLE_FONT)
	# Chữ số rộng bằng nhau thì đồng hồ và tốc độ không bị giật qua lại.
	font.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("tnum"): 1}
	return font


static func body_font(weight: int) -> Font:
	var font := FontVariation.new()
	font.base_font = _font_file(BODY_FONT)
	font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	return font


static func _font_file(path: String) -> Font:
	return load(path) if ResourceLoader.exists(path) else ThemeDB.fallback_font


## Biểu tượng trắng, tô lại bằng modulate. Mỗi cỡ dựng riêng từ SVG nên không bị rỗ khi thu nhỏ.
static func icon(icon_name: String, size := 24) -> Texture2D:
	var key := "%s@%d" % [icon_name, size]
	if not _icons.has(key):
		var path := ICON_PATH % icon_name
		var texture: Texture2D = load(path) if ResourceLoader.exists(path) else null
		if texture is DPITexture:
			texture = texture.duplicate()
			(texture as DPITexture).base_scale = size / ICON_BASE
		_icons[key] = texture
	return _icons[key]


static func picture(icon_name: String, size := 24, color := TEXT) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = icon(icon_name, size)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = Vector2(size, size)
	rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.modulate = color
	return rect


# --- Mảnh ghép giao diện ---

static func label(text: String, kind := &"Label") -> Label:
	var node := Label.new()
	node.text = text
	node.theme_type_variation = kind
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return node


static func button(text: String, icon_name := "", kind := &"Button", icon_size := 24) -> Button:
	var node := Button.new()
	node.text = text
	node.theme_type_variation = kind
	# Không nhận phím: nếu không Space, Enter, Tab lúc chơi sẽ bấm nhầm nút.
	node.focus_mode = Control.FOCUS_NONE
	node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if icon_name:
		node.icon = icon(icon_name, icon_size)
	add_sound(node)
	return node


static func add_sound(target: Button) -> void:
	target.pressed.connect(func() -> void: Sfx.ui(&"ui_click"))
	target.mouse_entered.connect(func() -> void:
		if not target.disabled:
			Sfx.ui(&"ui_hover"))


static func panel(kind := &"PanelContainer") -> PanelContainer:
	var node := PanelContainer.new()
	node.theme_type_variation = kind
	block_mouse(node)
	return node


## Chặn trọn chuột. Mặc định Godot vẫn cho lăn chuột lọt qua, thành ra cuộn trên bảng lại zoom cảnh 3D.
static func block_mouse(node: Control) -> void:
	node.mouse_filter = Control.MOUSE_FILTER_STOP
	node.mouse_force_pass_scroll_events = false


static func row(gap := 8) -> HBoxContainer:
	var node := HBoxContainer.new()
	node.add_theme_constant_override("separation", gap)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


static func column(gap := 8) -> VBoxContainer:
	var node := VBoxContainer.new()
	node.add_theme_constant_override("separation", gap)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


static func spacer() -> Control:
	var node := Control.new()
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


## Hình phím bấm nhỏ: "R", "Ctrl+Z"...
static func keycap(key: String) -> Control:
	var cap := panel(&"KeyCap")
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var text := label(key, &"KeyLabel")
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.add_child(text)
	return cap


## Gắn hình phím tắt vào mép phải của nút, đồng thời nới lề phải để chữ không chui xuống dưới phím.
static func add_key(target: Button, key: String) -> Control:
	var cap := keycap(key)
	cap.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	target.add_child(cap)
	dock(cap, Vector2(1.0, 0.5), Vector2(-10, -2))
	widen(target, 0.0, 26.0 + key.length() * 8.0)
	return cap


## Nới lề trái phải của riêng một nút.
static func widen(target: Button, left: float, right: float) -> void:
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		var style := theme().get_stylebox(state, target.theme_type_variation).duplicate() as StyleBoxFlat
		style.content_margin_left += left
		style.content_margin_right += right
		target.add_theme_stylebox_override(state, style)


## Một mẩu hướng dẫn phím. Phím bắt đầu bằng "mouse_" thì vẽ hình con chuột.
static func key_hint(keys: PackedStringArray, text: String) -> HBoxContainer:
	var line := row(4)
	for key in keys:
		line.add_child(picture(key, 24, Color.WHITE) if key.begins_with("mouse_") else keycap(key))
	line.add_child(label(" " + text, &"Hint"))
	return line


## Dòng hướng dẫn phím ở mép dưới màn hình.
static func hint_line(hints: Array) -> PanelContainer:
	var strip := panel(&"HintStrip")
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var line := row(20)
	strip.add_child(line)
	for hint: Array in hints:
		line.add_child(key_hint(hint[0], hint[1]))
	return strip


## Nút chứa nhiều dòng chữ: Button không tự nở theo nút con nên phải chép cỡ sang.
static func fill_button(target: Button, content: Control, pad: Vector2) -> void:
	var width := target.custom_minimum_size.x
	content.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	target.add_child(content)
	content.set_anchors_preset(Control.PRESET_FULL_RECT)
	content.offset_left = pad.x
	content.offset_top = pad.y
	content.offset_right = -pad.x
	content.offset_bottom = -pad.y
	var sync := func() -> void:
		var need := content.get_combined_minimum_size() + pad * 2.0
		target.custom_minimum_size = Vector2(maxf(width, need.x), need.y)
	content.minimum_size_changed.connect(sync)
	sync.call()


## Neo một bảng vào mép màn hình và cho nó nở về phía còn trống.
static func dock(node: Control, anchor: Vector2, offset: Vector2) -> void:
	node.anchor_left = anchor.x
	node.anchor_right = anchor.x
	node.anchor_top = anchor.y
	node.anchor_bottom = anchor.y
	node.offset_left = offset.x
	node.offset_right = offset.x
	node.offset_top = offset.y
	node.offset_bottom = offset.y
	var grow := [Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN]
	node.grow_horizontal = grow[roundi(anchor.x * 2.0)]
	node.grow_vertical = grow[roundi(anchor.y * 2.0)]


## 0.553 -> "56%". Làm tròn lên để còn sống thì không bao giờ ghi 0%.
static func percent(ratio: float) -> String:
	return "%d%%" % ceili(clampf(ratio, 0.0, 1.0) * 100.0 - 0.001)


## 1240 -> "1.240", kiểu viết số của tiếng Việt.
static func number(value: float) -> String:
	var digits := str(absi(roundi(value)))
	for at in range(digits.length() - 3, 0, -3):
		digits = digits.insert(at, ".")
	return ("-" if roundi(value) < 0 else "") + digits


# --- Theme ---

static func theme() -> Theme:
	if not _theme:
		_theme = _build_theme()
	return _theme


static func box(color: Color, radius: int, pad: Vector2) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.corner_detail = 10
	style.content_margin_left = pad.x
	style.content_margin_right = pad.x
	style.content_margin_top = pad.y
	style.content_margin_bottom = pad.y
	return style


static func outlined(style: StyleBoxFlat, color: Color, width: int) -> StyleBoxFlat:
	style.set_border_width_all(width)
	style.border_color = color
	return style


static func _build_theme() -> Theme:
	var t := Theme.new()
	var title := title_font()
	var strong := body_font(850)
	t.default_font = body_font(700)
	t.default_font_size = 17

	t.set_color(&"font_color", &"Label", TEXT)
	_label_kind(t, &"Title", title, 19, TEXT)
	_label_kind(t, &"Value", title, 19, TEXT)
	_label_kind(t, &"Strong", strong, 17, TEXT)
	_label_kind(t, &"Small", body_font(700), 15, DIM)
	_label_kind(t, &"Hint", body_font(750), 15, TEXT)
	_label_kind(t, &"KeyLabel", strong, 14, INK)
	t.set_constant(&"line_spacing", &"Small", -2)

	# Kính tối mờ, bo tròn to: khung chung của mọi bảng.
	var glass := outlined(box(Color(INK, 0.88), 20, Vector2(18, 16)), Color("2C3551", 0.94), 2)
	glass.shadow_color = Color(0, 0, 0, 0.2)
	glass.shadow_size = 6
	glass.shadow_offset = Vector2(0, 4)
	t.set_stylebox(&"panel", &"PanelContainer", glass)
	var bar := glass.duplicate() as StyleBoxFlat
	bar.set_content_margin_all(10)
	_panel_kind(t, &"Bar", bar)
	var solid := glass.duplicate() as StyleBoxFlat
	solid.bg_color = SOLID
	solid.border_color = SOLID.lightened(0.24)
	_panel_kind(t, &"Solid", solid)
	_panel_kind(t, &"Inset", box(Color(0, 0, 0, 0.28), 12, Vector2(10, 6)))
	_panel_kind(t, &"HintStrip", box(Color(INK, 0.66), 15, Vector2(14, 3)))
	_panel_kind(t, &"WarnBox", outlined(box(Color(YELLOW, 0.13), 12, Vector2(10, 8)), Color(YELLOW, 0.55), 2))
	_panel_kind(t, &"ErrorBox", outlined(box(Color(RED, 0.18), 12, Vector2(10, 8)), Color(RED, 0.75), 2))
	var toast := solid.duplicate() as StyleBoxFlat
	toast.set_corner_radius_all(16)
	toast.content_margin_top = 10
	toast.content_margin_bottom = 10
	_panel_kind(t, &"Toast", toast)
	var toast_error := toast.duplicate() as StyleBoxFlat
	toast_error.bg_color = RED.darkened(0.12)
	toast_error.border_color = RED.lightened(0.35)
	_panel_kind(t, &"ToastError", toast_error)

	var badge := _recolored(bar, BLUE)
	badge.content_margin_left = 18
	badge.content_margin_right = 20
	_panel_kind(t, &"BlueBadge", badge)
	_panel_kind(t, &"ResultWell", box(Color(0, 0, 0, 0.28), 14, Vector2(20, 12)))
	_panel_kind(t, &"AlarmBar", _recolored(bar, RED))
	_panel_kind(t, &"WonHead", box(YELLOW, 16, Vector2(24, 10)))
	_panel_kind(t, &"LostHead", box(RED, 16, Vector2(24, 10)))

	var divider := StyleBoxLine.new()
	divider.vertical = true
	divider.color = Color(1, 1, 1, 0.14)
	divider.thickness = 2
	divider.grow_begin = -6
	divider.grow_end = -6
	t.set_stylebox(&"separator", &"VSeparator", divider)
	t.set_constant(&"separation", &"VSeparator", 10)

	var cap := box(Color("E4E9F5"), 6, Vector2(7, 0))
	cap.border_width_bottom = 3
	cap.border_color = Color("9AA6C2")
	cap.content_margin_bottom = 3
	_panel_kind(t, &"KeyCap", cap)

	_button_kind(t, &"Button", CARD, TEXT, body_font(800), 17, Vector2(12, 7), 4)
	_button_kind(t, &"YellowButton", YELLOW, INK, title, 21, Vector2(18, 10), 6)
	_button_kind(t, &"BlueButton", BLUE, TEXT, title, 21, Vector2(18, 10), 6)
	# Nút bật/tắt: lúc bật phải nổi hẳn màu lên, không chỉ lún xuống.
	_button_kind(t, &"ToggleButton", CARD, TEXT, body_font(800), 17, Vector2(12, 7), 4)
	for state: StringName in [&"pressed", &"hover_pressed"]:
		var on := t.get_stylebox(state, &"ToggleButton") as StyleBoxFlat
		on.bg_color = BLUE if state == &"pressed" else BLUE.lightened(0.12)
		on.border_color = BLUE.darkened(0.35)

	# Công tắc hai nấc "Tự đánh / Tự lái" và ô đang bật bên trong nó.
	t.set_type_variation(&"SwitchButton", &"Button")
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		var lit := state == &"hover"
		var well := outlined(box(Color(INK, 0.88), 18, Vector2.ZERO), CARD.lightened(0.34 if lit else 0.0), 2)
		t.set_stylebox(state, &"SwitchButton", well)
	t.set_stylebox(&"focus", &"SwitchButton", StyleBoxEmpty.new())
	_panel_kind(t, &"SwitchOff", box(Color.TRANSPARENT, 13, Vector2(14, 5)))
	_panel_kind(t, &"SwitchOn", box(BLUE, 13, Vector2(14, 5)))

	_row_kind(t, &"RowButton", CARD.lerp(RED, 0.18), RED)
	_row_kind(t, &"CardButton", CARD.lightened(0.1), YELLOW)

	t.set_stylebox(&"panel", &"TooltipPanel", outlined(box(SOLID, 10, Vector2(12, 7)), SOLID.lightened(0.24), 2))
	t.set_color(&"font_color", &"TooltipLabel", TEXT)
	t.set_font_size(&"font_size", &"TooltipLabel", 16)

	t.set_stylebox(&"slider", &"HSlider", box(Color(0, 0, 0, 0.4), 5, Vector2(0, 5)))
	t.set_stylebox(&"grabber_area", &"HSlider", box(YELLOW.darkened(0.12), 5, Vector2(0, 5)))
	t.set_stylebox(&"grabber_area_highlight", &"HSlider", box(YELLOW, 5, Vector2(0, 5)))
	for state: StringName in [&"grabber", &"grabber_highlight", &"grabber_disabled"]:
		t.set_icon(state, &"HSlider", icon("knob", 22))

	var grabber := box(Color(1, 1, 1, 0.28), 4, Vector2(4, 0))
	t.set_stylebox(&"scroll", &"VScrollBar", box(Color(0, 0, 0, 0.25), 4, Vector2(4, 0)))
	for state: StringName in [&"grabber", &"grabber_highlight", &"grabber_pressed"]:
		t.set_stylebox(state, &"VScrollBar", grabber)
	return t


static func _label_kind(t: Theme, kind: StringName, font: Font, size: int, color: Color) -> void:
	t.set_type_variation(kind, &"Label")
	t.set_font(&"font", kind, font)
	t.set_font_size(&"font_size", kind, size)
	t.set_color(&"font_color", kind, color)


static func _panel_kind(t: Theme, kind: StringName, style: StyleBox) -> void:
	t.set_type_variation(kind, &"PanelContainer")
	t.set_stylebox(&"panel", kind, style)


static func _recolored(style: StyleBoxFlat, color: Color) -> StyleBoxFlat:
	var copy := style.duplicate() as StyleBoxFlat
	copy.bg_color = color
	copy.border_color = color.lightened(0.25)
	return copy


## Nút dày kiểu đồ chơi: có gờ tối ở đáy, bấm vào thì cả nút lún xuống.
static func _button_kind(
		t: Theme, kind: StringName, color: Color, ink: Color, font: Font, size: int, pad: Vector2, lip: int
) -> void:
	if kind != &"Button":
		t.set_type_variation(kind, &"Button")
	var sink := lip - 2
	var normal := box(color, 13, pad)
	normal.border_width_bottom = lip
	normal.border_color = color.darkened(0.36)
	normal.content_margin_bottom = pad.y + lip
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = color.lightened(0.14)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = color.darkened(0.06)
	pressed.border_width_bottom = 2
	pressed.expand_margin_top = -sink
	pressed.content_margin_top = pad.y + sink
	pressed.content_margin_bottom = pad.y + lip - sink
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.32, 0.36, 0.46, 0.42)
	disabled.border_color = Color(0, 0, 0, 0.22)
	t.set_stylebox(&"normal", kind, normal)
	t.set_stylebox(&"hover", kind, hover)
	t.set_stylebox(&"pressed", kind, pressed)
	t.set_stylebox(&"hover_pressed", kind, pressed.duplicate())
	t.set_stylebox(&"disabled", kind, disabled)
	t.set_stylebox(&"focus", kind, StyleBoxEmpty.new())
	for state: String in ["font", "icon"]:
		for suffix: String in ["_color", "_hover_color", "_pressed_color", "_hover_pressed_color", "_focus_color"]:
			var item := state + suffix
			if state == "icon" and suffix == "_color":
				item = "icon_normal_color"
			t.set_color(item, kind, ink)
		t.set_color(state + "_disabled_color", kind, Color(1, 1, 1, 0.34))
	t.set_font(&"font", kind, font)
	t.set_font_size(&"font_size", kind, size)
	t.set_constant(&"h_separation", kind, 8)


## Ô chọn phẳng (thẻ khối, dòng đối thủ): được chọn thì có viền màu.
static func _row_kind(t: Theme, kind: StringName, fill: Color, accent: Color) -> void:
	t.set_type_variation(kind, &"Button")
	var normal := box(CARD, 14, Vector2.ZERO)
	var hover := outlined(box(CARD.lightened(0.12), 14, Vector2.ZERO), CARD.lightened(0.34), 2)
	var chosen := outlined(box(fill, 14, Vector2.ZERO), accent, 4)
	t.set_stylebox(&"normal", kind, normal)
	t.set_stylebox(&"hover", kind, hover)
	t.set_stylebox(&"pressed", kind, chosen)
	t.set_stylebox(&"hover_pressed", kind, chosen)
	t.set_stylebox(&"disabled", kind, normal)
	t.set_stylebox(&"focus", kind, StyleBoxEmpty.new())


## Gốc của một màn hình: phủ kín cửa sổ nhưng không chặn chuột, để cú bấm lọt xuống cảnh 3D.
class Screen extends Control:
	const BASE := Vector2(1600, 900)

	func _init() -> void:
		theme = UiStyle.theme()
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _enter_tree() -> void:
		get_viewport().size_changed.connect(_fit)
		_fit()

	func _exit_tree() -> void:
		get_viewport().size_changed.disconnect(_fit)

	# Khung vẽ nhỏ hơn 1600x900 thì thu nhỏ cả giao diện, đỡ hơn để các bảng đè lên nhau.
	func _fit() -> void:
		var view := get_viewport_rect().size
		var shrink := clampf(minf(view.x / BASE.x, view.y / BASE.y), 0.1, 1.0)
		scale = Vector2.ONE * shrink
		size = view / shrink


## Thanh đo (điểm, máu). Phần vừa mất còn sáng lại một nhịp rồi mới tụt, nhìn là biết đòn nặng hay nhẹ.
class Meter extends Control:
	const HOLD := 0.35

	var color := UiStyle.YELLOW:
		set(value):
			color = value
			queue_redraw()
	## Vơi dần về bên phải (thanh máu bên trái đồng hồ).
	var from_right := false
	var ticks := 0

	var _value := 1.0
	var _shown := 1.0
	var _ghost := 1.0
	var _hold := 0.0
	var _style := StyleBoxFlat.new()

	func _init(height: float) -> void:
		custom_minimum_size.y = height
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_style.set_corner_radius_all(int(height / 2.0))
		set_process(false)

	func set_ratio(value: float) -> void:
		value = clampf(value, 0.0, 1.0) if is_finite(value) else 0.0
		if is_equal_approx(value, _value):
			return
		if value < _value:
			_hold = HOLD
		_value = value
		set_process(true)

	## Nhảy thẳng tới giá trị, không chạy hiệu ứng.
	func snap(value: float) -> void:
		_value = clampf(value, 0.0, 1.0) if is_finite(value) else 0.0
		_shown = _value
		_ghost = _value
		set_process(false)
		queue_redraw()

	func _process(delta: float) -> void:
		_shown = lerpf(_shown, _value, 1.0 - exp(-14.0 * delta))
		if absf(_shown - _value) < 0.002:
			_shown = _value
		_hold -= delta
		if _hold <= 0.0:
			_ghost = move_toward(_ghost, _shown, delta * 0.7)
		_ghost = maxf(_ghost, _shown)
		queue_redraw()
		set_process(_shown != _value or _ghost != _shown)

	func _draw() -> void:
		_draw_part(1.0, Color(0, 0, 0, 0.45), 0.0)
		_draw_part(_ghost, Color("FFE2A0"), 3.0)
		_draw_part(_shown, color, 3.0)
		if size.y >= 18.0:
			var shine := _part_rect(_shown, 3.0).grow_individual(-7.0, -3.0, -7.0, 0.0)
			shine.size.y = size.y * 0.16
			if shine.size.x > 6.0:
				_style.bg_color = Color(1, 1, 1, 0.3)
				draw_style_box(_style, shine)
		for i in range(1, ticks):
			var x := size.x * i / ticks
			draw_line(Vector2(x, 4), Vector2(x, size.y - 4), Color(0, 0, 0, 0.3), 2.0)

	func _draw_part(ratio: float, tint: Color, inset: float) -> void:
		if ratio <= 0.0:
			return
		_style.bg_color = tint
		draw_style_box(_style, _part_rect(ratio, inset))

	func _part_rect(ratio: float, inset: float) -> Rect2:
		var full := Rect2(Vector2.ZERO, size).grow(-inset)
		# Còn chút xíu vẫn phải nhìn thấy, đừng để thanh trông như đã cạn.
		var width := maxf(full.size.x * ratio, full.size.y) if ratio > 0.0 else 0.0
		var x := full.end.x - width if from_right else full.position.x
		return Rect2(x, full.position.y, width, full.size.y)
