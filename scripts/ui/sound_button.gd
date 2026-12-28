class_name SoundButton
extends Button

## Nút âm lượng, dùng chung cho xưởng và trận đấu: bấm để mở bảng chỉnh nhạc và hiệu ứng,
## phím N tắt bật toàn bộ tiếng. Mức đã chỉnh được nhớ cho lần chơi sau.

const GAP := 18.0
const ROWS: Array[Array] = [["music", "Nhạc", Sfx.MUSIC_BUS], ["sound", "Hiệu ứng", Sfx.EFFECTS_BUS]]

var _layer := Control.new()
var _panel := UiStyle.panel(&"Solid")
var _switch: Button


## `screen` là khung giao diện chứa bảng chỉnh, phủ lên mọi thứ khác.
func _init(screen: Control) -> void:
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = "Âm lượng (N: tắt bật tiếng)"
	UiStyle.add_sound(self)
	pressed.connect(_toggle_panel)

	# Tấm chắn trong suốt: bấm ra ngoài là đóng bảng.
	UiStyle.block_mouse(_layer)
	_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.z_index = 5
	_layer.hide()
	_layer.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			_layer.hide())
	screen.add_child(_layer)
	_layer.add_child(_panel)
	var list := UiStyle.column(12)
	_panel.add_child(list)
	for info in ROWS:
		list.add_child(_slider(info[0], info[1], info[2]))
	_switch = UiStyle.button("")
	_switch.pressed.connect(_toggle_mute)
	UiStyle.add_key(_switch, "N")
	list.add_child(_switch)
	_refresh()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_N:
		_toggle_mute()


func _slider(icon_name: String, title: String, bus: StringName) -> Control:
	var line := UiStyle.row(12)
	line.add_child(UiStyle.picture(icon_name, 24, UiStyle.YELLOW))
	var text := UiStyle.label(title, &"Strong")
	text.custom_minimum_size.x = 78
	line.add_child(text)
	var bar := HSlider.new()
	bar.max_value = 1.0
	bar.step = 0.05
	bar.value = Sfx.volume(bus)
	bar.focus_mode = Control.FOCUS_NONE
	bar.custom_minimum_size = Vector2(180, 24)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(bar)
	var value := UiStyle.label(UiStyle.percent(bar.value), &"Value")
	value.custom_minimum_size.x = 56
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(value)
	bar.value_changed.connect(func(now: float) -> void:
		value.text = UiStyle.percent(now)
		Sfx.set_volume(bus, now))
	bar.drag_ended.connect(func(_changed: bool) -> void:
		Sfx.ui(&"ui_ok")  # nghe thử ngay mức vừa chỉnh
		Sfx.save_settings())
	return line


## Bảng mở về phía còn chỗ: nút ở nửa trên màn hình thì mở xuống, ở nửa dưới thì mở lên.
func _toggle_panel() -> void:
	_layer.visible = not _layer.visible
	if not _layer.visible:
		return
	_panel.reset_size()
	var spot := _layer.get_global_transform().affine_inverse() * get_global_transform() * Vector2.ZERO
	var room := _layer.size - _panel.size
	var below := spot.y < _layer.size.y * 0.5
	_panel.position = Vector2(
			clampf(spot.x + (size.x - _panel.size.x) * 0.5, minf(GAP, room.x), maxf(room.x - GAP, 0.0)),
			spot.y + size.y + GAP if below else spot.y - _panel.size.y - GAP)


func _toggle_mute() -> void:
	Sfx.set_muted(not Sfx.muted())
	Sfx.save_settings()
	_refresh()


func _refresh() -> void:
	var off := Sfx.muted()
	icon = UiStyle.icon("mute" if off else "sound", 24)
	_switch.icon = UiStyle.icon("sound" if off else "mute", 24)
	_switch.text = "Bật tiếng" if off else "Tắt tiếng"
