class_name BattleHud
extends CanvasLayer

## Giao diện trận đấu và lái thử: máu hai bên, đồng hồ, vũ khí còn lại, bảng kết quả.
## Chỉ hiển thị và phát tín hiệu; luật thắng thua do code game giữ.

signal garage_pressed
signal rematch_pressed
signal auto_toggled
signal camera_pressed

const EDGE := 16.0
const LOW_CORE := 0.3
const DRIVE_HINTS := 2 # hai mục đầu của HINTS chỉ có tác dụng khi tự lái
const HINTS := [
	[["W", "A", "S", "D"], "lái"],
	[["Space"], "bắn"],
	[["Tab"], "tự đánh, tự lái"],
	[["C"], "đổi camera"],
	[["Esc"], "về xưởng"],
]

var _screen := UiStyle.Screen.new()
var _sides: Array[SidePanel] = []
var _badge: PanelContainer
var _timer_panel: PanelContainer
var _timer: Label
var _alarm: PanelContainer
var _stripes: Array[HazardStripes] = []
var _vignette: TextureRect
var _hints: Container
var _modes: Array[PanelContainer] = []
var _speed: Label
var _weapons: Dictionary[String, Label] = {}
var _banner: Label
var _banner_tween: Tween
var _result: Control
var _rays: Rays
var _result_panel: PanelContainer
var _result_head: PanelContainer
var _result_icon: TextureRect
var _result_title: Label
var _result_well: PanelContainer
var _result_lines: VBoxContainer
var _result_tween: Tween
var _closing := false
var _clock := 0.0


func _init() -> void:
	layer = 10
	# Bảng kết quả vẫn bấm được khi game tạm dừng cây cảnh.
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_screen)
	_build_vignette()
	_build_top()
	_build_alarm()
	_build_gauges()
	_build_switch()
	_build_buttons()
	_build_banner()
	_build_result()
	set_auto(false)
	set_weapons(0, 0, 0)
	set_process(false)


## mode: "battle" (đủ hai bên và đồng hồ) hoặc "test" (chỉ có xe của mình).
func setup(mode: String, name_a: String, name_b: String, colors: Array[Color]) -> void:
	var fighting := mode != "test"
	_badge.visible = not fighting
	_timer_panel.visible = fighting
	_sides[1].visible = fighting
	_sides[0].title.text = name_a
	_sides[1].title.text = name_b
	for i in 2:
		_sides[i].recolor(colors[i])
		_sides[i].reset()
	set_time(0.0, false)
	set_speed(0.0)
	hide_result()
	_banner.hide()


func set_side(side: int, core: float, body: float) -> void:
	_sides[side].show_health(core, body)
	_update_processing()


func set_time(seconds_left: float, closing: bool) -> void:
	var seconds := maxi(ceili(seconds_left), 0)
	_timer.text = "%d:%02d" % [seconds / 60, seconds % 60]
	# Mười giây cuối đổi màu để kịp chuẩn bị trước khi tường ép vào.
	var urgent := seconds <= 10 and seconds > 0 and not closing
	_timer.add_theme_color_override(&"font_color", UiStyle.YELLOW if urgent else UiStyle.TEXT)
	if closing == _closing:
		return
	_closing = closing
	_timer_panel.theme_type_variation = &"AlarmBar" if closing else &"Bar"
	_alarm.visible = closing
	_vignette.visible = closing
	_timer.offset_transform_scale = Vector2.ONE
	_update_processing()


func set_auto(on: bool) -> void:
	for i in _modes.size():
		var active := on == (i == 0)
		_modes[i].theme_type_variation = &"SwitchOn" if active else &"SwitchOff"
		_modes[i].modulate.a = 1.0 if active else 0.55
	for i in DRIVE_HINTS:
		(_hints.get_child(i) as Control).modulate.a = 0.4 if on else 1.0


func set_speed(kmh: float) -> void:
	_speed.text = str(absi(roundi(kmh)))


func set_weapons(guns: int, saws: int, bombs: int) -> void:
	var counts := {gun = guns, saw = saws, bomb = bombs}
	for key: String in counts:
		_weapons[key].text = str(counts[key])
		(_weapons[key].get_parent() as Control).modulate.a = 1.0 if counts[key] > 0 else 0.35


func banner(text: String, seconds := 1.2, color := Color.WHITE) -> void:
	_banner.text = text
	_banner.add_theme_color_override(&"font_color", color)
	_banner.modulate.a = 1.0
	_banner.offset_transform_scale = Vector2.ONE
	_banner.show()
	if _banner_tween:
		_banner_tween.kill()
	if not is_inside_tree():
		return
	_banner.offset_transform_scale = Vector2.ONE * 1.7
	# Game hay quay chậm lúc nổ lõi, chữ thì vẫn chạy đúng nhịp.
	_banner_tween = create_tween().set_ignore_time_scale()
	_banner_tween.tween_property(_banner, "offset_transform_scale", Vector2.ONE, 0.22) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_banner_tween.tween_interval(maxf(seconds - 0.4, 0.0))
	_banner_tween.tween_property(_banner, "modulate:a", 0.0, 0.18)
	_banner_tween.tween_callback(_banner.hide)


func show_result(title: String, lines: PackedStringArray, won: bool) -> void:
	_result_title.text = title
	var ink := UiStyle.INK if won else UiStyle.TEXT
	_result_title.add_theme_color_override(&"font_color", ink)
	_result_head.theme_type_variation = &"WonHead" if won else &"LostHead"
	_result_icon.texture = UiStyle.icon("trophy" if won else "broken", 52)
	_result_icon.modulate = ink
	_rays.visible = won
	for old in _result_lines.get_children():
		_result_lines.remove_child(old)
		old.queue_free()
	for line in lines:
		_result_lines.add_child(_result_line(line))
	_result_well.visible = not lines.is_empty()
	_result.show()
	_result.modulate.a = 1.0
	if _result_tween:
		_result_tween.kill()
	if not is_inside_tree():
		return
	_result.modulate.a = 0.0
	_result_panel.offset_transform_scale = Vector2.ONE * 0.8
	_result_tween = create_tween().set_ignore_time_scale().set_parallel()
	_result_tween.tween_property(_result, "modulate:a", 1.0, 0.18)
	_result_tween.tween_property(_result_panel, "offset_transform_scale", Vector2.ONE, 0.32) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func hide_result() -> void:
	if _result_tween:
		_result_tween.kill()
	_result.hide()


func _process(delta: float) -> void:
	_clock += delta
	var beat := 0.5 + 0.5 * sin(_clock * 7.0)
	for side in _sides:
		side.pulse(beat)
	if _closing:
		_vignette.modulate.a = lerpf(0.45, 1.0, beat)
		_timer.offset_transform_scale = Vector2.ONE * lerpf(1.0, 1.12, beat)
		for stripes in _stripes:
			stripes.shift = _clock * 30.0


func _update_processing() -> void:
	set_process(_closing or _sides.any(func(side: SidePanel) -> bool: return side.low))


# --- Phía trên: máu hai bên và đồng hồ ---

func _build_top() -> void:
	var top := UiStyle.row(10)
	UiStyle.dock(top, Vector2(0.5, 0.0), Vector2(0, EDGE))
	_screen.add_child(top)

	_badge = UiStyle.panel(&"BlueBadge")
	_badge.hide()
	var badge_line := UiStyle.row(10)
	_badge.add_child(badge_line)
	badge_line.add_child(UiStyle.picture("steer", 34))
	var badge_text := UiStyle.label("LÁI THỬ", &"Title")
	badge_text.add_theme_font_size_override(&"font_size", 28)
	badge_line.add_child(badge_text)
	top.add_child(badge_line.get_parent())

	_sides.append(SidePanel.new(UiStyle.BLUE, false))
	_sides.append(SidePanel.new(UiStyle.RED, true))
	_timer_panel = UiStyle.panel(&"Bar")
	_timer_panel.custom_minimum_size.x = 150
	_timer = UiStyle.label("0:00", &"Title")
	_timer.add_theme_font_size_override(&"font_size", 46)
	_timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer.offset_transform_enabled = true
	_timer.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	_timer_panel.add_child(_timer)
	for node: Control in [_sides[0], _timer_panel, _sides[1]]:
		top.add_child(node)


func _build_vignette() -> void:
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.62, 1.0])
	fade.colors = PackedColorArray([Color(UiStyle.RED, 0.0), Color(UiStyle.RED, 0.0), Color(UiStyle.RED, 0.85)])
	var texture := GradientTexture2D.new()
	texture.gradient = fade
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 1.0)
	texture.width = 256
	texture.height = 144
	_vignette = TextureRect.new()
	_vignette.texture = texture
	_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.hide()
	_screen.add_child(_vignette)


func _build_alarm() -> void:
	_alarm = UiStyle.panel(&"AlarmBar")
	_alarm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiStyle.dock(_alarm, Vector2(0.5, 0.0), Vector2(0, 134))
	_alarm.hide()
	_screen.add_child(_alarm)
	var line := UiStyle.row(14)
	_alarm.add_child(line)
	var text := UiStyle.label("Tường gai đang ép vào!", &"Title")
	text.add_theme_font_size_override(&"font_size", 24)
	for i in 2:
		_stripes.append(HazardStripes.new())
	line.add_child(_stripes[0])
	line.add_child(text)
	line.add_child(_stripes[1])


# --- Phía dưới: tốc độ, vũ khí, chế độ lái, nút ---

func _build_gauges() -> void:
	var panel := UiStyle.panel(&"Bar")
	UiStyle.dock(panel, Vector2(0.0, 1.0), Vector2(EDGE, -EDGE))
	_screen.add_child(panel)
	var line := UiStyle.row(12)
	panel.add_child(line)
	_speed = UiStyle.label("0", &"Title")
	_speed.add_theme_font_size_override(&"font_size", 42)
	_speed.custom_minimum_size.x = 84
	_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(_speed)
	line.add_child(UiStyle.label("km/h", &"Small"))
	line.add_child(VSeparator.new())
	for key: String in ["gun", "saw", "bomb"]:
		var item := UiStyle.row(6)
		item.add_child(UiStyle.picture(key, 30))
		_weapons[key] = UiStyle.label("0", &"Value")
		_weapons[key].add_theme_font_size_override(&"font_size", 24)
		_weapons[key].custom_minimum_size.x = 24
		item.add_child(_weapons[key])
		line.add_child(item)


func _build_switch() -> void:
	var strip := UiStyle.hint_line(HINTS)
	UiStyle.dock(strip, Vector2(0.5, 1.0), Vector2(0, -10))
	_screen.add_child(strip)
	_hints = strip.get_child(0)

	var switch := UiStyle.button("", "", &"SwitchButton")
	switch.tooltip_text = "Bấm để đổi người cầm lái"
	UiStyle.block_mouse(switch)
	switch.pressed.connect(auto_toggled.emit)
	var line := UiStyle.row(4)
	# "Tự lái" dễ bị hiểu nhầm là xe tự chạy, nên ghi rõ ai cầm lái.
	for mode: Array in [["robot", "Tự đánh", "Máy cầm lái"], ["steer", "Tự lái", "Bạn cầm lái"]]:
		var segment := UiStyle.panel(&"SwitchOff")
		segment.custom_minimum_size.x = 158
		var inside := UiStyle.row(10)
		segment.add_child(inside)
		inside.add_child(UiStyle.picture(mode[0], 30))
		var texts := UiStyle.column(-4)
		texts.add_child(UiStyle.label(mode[1], &"Strong"))
		var who := UiStyle.label(mode[2], &"Small")
		who.add_theme_color_override(&"font_color", UiStyle.TEXT)
		texts.add_child(who)
		inside.add_child(texts)
		_modes.append(segment)
		line.add_child(segment)
	UiStyle.fill_button(switch, line, Vector2(5, 5))
	UiStyle.dock(switch, Vector2(0.5, 1.0), Vector2(0, -48))
	_screen.add_child(switch)


func _build_buttons() -> void:
	var panel := UiStyle.panel(&"Bar")
	UiStyle.dock(panel, Vector2(1.0, 1.0), Vector2(-EDGE, -EDGE))
	_screen.add_child(panel)
	var line := UiStyle.row(8)
	panel.add_child(line)
	line.add_child(SoundButton.new(_screen))
	var camera := UiStyle.button("Đổi camera", "camera")
	camera.pressed.connect(camera_pressed.emit)
	line.add_child(camera)
	var garage := UiStyle.button("Về xưởng", "garage")
	garage.pressed.connect(garage_pressed.emit)
	line.add_child(garage)


func _build_banner() -> void:
	_banner = UiStyle.label("", &"Title")
	_banner.add_theme_font_size_override(&"font_size", 170)
	_banner.add_theme_color_override(&"font_outline_color", UiStyle.INK)
	_banner.add_theme_constant_override(&"outline_size", 36)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.offset_transform_enabled = true
	_banner.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	_banner.hide()
	UiStyle.dock(_banner, Vector2(0.5, 0.5), Vector2(0, -90))
	_screen.add_child(_banner)


# --- Bảng kết quả ---

func _build_result() -> void:
	_result = ColorRect.new()
	UiStyle.block_mouse(_result)
	(_result as ColorRect).color = Color(UiStyle.INK, 0.62)
	_result.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result.hide()
	_screen.add_child(_result)
	_rays = Rays.new()
	_rays.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result.add_child(_rays)

	_result_panel = UiStyle.panel(&"Solid")
	_result_panel.custom_minimum_size.x = 560
	_result_panel.offset_transform_enabled = true
	_result_panel.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	UiStyle.dock(_result_panel, Vector2(0.5, 0.5), Vector2.ZERO)
	_result.add_child(_result_panel)
	var list := UiStyle.column(16)
	_result_panel.add_child(list)

	_result_head = UiStyle.panel(&"WonHead")
	list.add_child(_result_head)
	var head := UiStyle.row(16)
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	_result_head.add_child(head)
	_result_icon = UiStyle.picture("trophy", 52)
	head.add_child(_result_icon)
	_result_title = UiStyle.label("", &"Title")
	_result_title.add_theme_font_size_override(&"font_size", 44)
	head.add_child(_result_title)

	_result_well = UiStyle.panel(&"ResultWell")
	list.add_child(_result_well)
	_result_lines = UiStyle.column(6)
	_result_well.add_child(_result_lines)

	var buttons := UiStyle.row(12)
	list.add_child(buttons)
	for info: Array in [["Về xưởng", "garage", &"BlueButton", garage_pressed], ["Đấu lại", "retry", &"YellowButton", rematch_pressed]]:
		var button := UiStyle.button(info[0], info[1], info[2], 28)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 62
		# Biểu tượng của Button luôn dính mép trái; ép lề vào cho nó đứng cạnh chữ.
		UiStyle.widen(button, 38.0, 38.0)
		button.pressed.connect((info[3] as Signal).emit)
		buttons.add_child(button)


## "Thời gian: 0:42" thì tách thành hai cột cho dễ đọc, câu thường thì căn giữa.
func _result_line(text: String) -> Control:
	var cut := text.find(": ")
	var name_label := UiStyle.label(text if cut < 0 else text.left(cut))
	name_label.add_theme_font_size_override(&"font_size", 19)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if cut < 0:
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		return name_label
	var line := UiStyle.row(12)
	line.add_child(name_label)
	line.add_child(UiStyle.label(text.substr(cut + 2), &"Value"))
	return line


## Tên, máu lõi và số khối còn lại của một xe. Xe bên phải thì lật ngược để hai thanh cùng tụt về phía đồng hồ.
class SidePanel extends PanelContainer:
	var title: Label
	var low := false
	var _color: Color
	var _core: UiStyle.Meter
	var _core_text: Label
	var _body: UiStyle.Meter
	var _body_text: Label

	func _init(color: Color, mirrored: bool) -> void:
		_color = color
		theme_type_variation = &"Bar"
		UiStyle.block_mouse(self)
		custom_minimum_size.x = 520
		var list := UiStyle.column(5)
		add_child(list)
		title = UiStyle.label("", &"Title")
		title.add_theme_font_size_override(&"font_size", 21)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if mirrored else HORIZONTAL_ALIGNMENT_LEFT
		_core_text = UiStyle.label("", &"Strong")
		_body_text = UiStyle.label("", &"Small")
		_core = UiStyle.Meter.new(28)
		_core.ticks = 4
		_body = UiStyle.Meter.new(12)
		_body.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for meter: UiStyle.Meter in [_core, _body]:
			meter.from_right = not mirrored
		recolor(color)
		list.add_child(_line([title, _core_text], mirrored))
		list.add_child(_core)
		list.add_child(_line([_body_text, _body], mirrored))
		reset()

	func recolor(color: Color) -> void:
		_color = color
		_core.color = color
		_body.color = color.lightened(0.35)

	func reset() -> void:
		show_health(1.0, 1.0)
		_core.snap(1.0)
		_body.snap(1.0)

	func show_health(core: float, body: float) -> void:
		_core.set_ratio(core)
		_body.set_ratio(body)
		_core_text.text = "Lõi %s" % UiStyle.percent(core)
		_body_text.text = "Còn %s khối" % UiStyle.percent(body)
		low = core > 0.0 and core < LOW_CORE
		if not low:
			pulse(0.0)

	## Lõi sắp nổ thì thanh máu nhấp nháy.
	func pulse(beat: float) -> void:
		var flash := beat if low else 0.0
		_core.color = _color.lerp(Color.WHITE, flash * 0.6)
		_core_text.modulate = Color.WHITE.lerp(UiStyle.YELLOW, 1.0 if low else 0.0)

	func _line(nodes: Array[Control], mirrored: bool) -> HBoxContainer:
		var line := UiStyle.row(12)
		if mirrored:
			nodes.reverse()
		for node in nodes:
			line.add_child(node)
		return line


## Sọc vàng đen chạy ngang, kiểu băng cảnh báo công trường.
class HazardStripes extends Control:
	const STEP := 26.0

	var shift := 0.0:
		set(value):
			shift = value
			queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(96, 26)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), UiStyle.INK)
		var x := fposmod(shift, STEP) - STEP - size.y
		while x < size.x:
			draw_colored_polygon(PackedVector2Array([
				Vector2(x, size.y), Vector2(x + size.y, 0),
				Vector2(x + size.y + STEP / 2.0, 0), Vector2(x + STEP / 2.0, size.y),
			]), UiStyle.YELLOW)
			x += STEP


## Tia sáng xoay chậm phía sau bảng kết quả khi thắng.
class Rays extends Control:
	const COUNT := 14

	var _turn := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		if is_visible_in_tree():
			_turn += delta * 0.12
			queue_redraw()

	func _draw() -> void:
		var center := size / 2.0
		var reach := size.y * 0.8
		var half := PI / COUNT / 2.0
		var glow := PackedColorArray([Color(UiStyle.YELLOW, 0.26), Color(UiStyle.YELLOW, 0.0), Color(UiStyle.YELLOW, 0.0)])
		for i in COUNT:
			var angle := _turn + TAU * i / COUNT
			draw_polygon(PackedVector2Array([
				center,
				center + Vector2.from_angle(angle - half) * reach,
				center + Vector2.from_angle(angle + half) * reach,
			]), glow)
