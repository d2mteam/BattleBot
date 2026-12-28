class_name BuildHud
extends CanvasLayer

## Giao diện xưởng: bảng khối, chỉ số xe, chọn đối thủ, thanh công cụ.
## Chỉ hiển thị và phát tín hiệu; chiếc xe và luật chơi do code game giữ.

signal part_selected(id: StringName)
signal mirror_toggled(on: bool)
signal undo_pressed
signal redo_pressed
signal clear_pressed
signal preset_chosen(key: String)
signal slot_saved(index: int)
signal slot_loaded(index: int)
signal test_pressed
signal fight_pressed(enemy_key: String)
signal budget_chosen(points: int)
signal paint_chosen(color: Color, is_trim: bool)

const SLOTS := 3
const EDGE := 20.0
const TOOLBAR_TOP := 16.0
const SIDE_TOP := 96.0
const SIDE_WIDTH := 284.0
const ENEMY_LIST_MAX := 346.0
const PALETTE_BOTTOM := 48.0
const BUDGETS: Array[int] = [0, 100, 200, 500]  ## 0 = không giới hạn
const HINTS := [
	[["Q"], "khung / vũ khí"],
	[["1–9", "0"], "chọn khối"],
	[["mouse_left"], "đặt"],
	[["mouse_right"], "xóa"],
	[["R", "T"], "xoay khối"],
	[["mouse_drag", "Mũi tên"], "xoay góc nhìn"],
	[["mouse_wheel"], "zoom"],
	[["Ctrl+Z", "Ctrl+Y"], "hoàn tác, làm lại"],
]

## Màu sơn thân và màu viền.
const PAINTS: Array[Color] = [Color("3D7BFF"), Color("E5484D"), Color("FF7A1F"), Color("FFC233"),
		Color("36C46B"), Color("1FC8D6"), Color("9B4DFF"), Color("FF5FB0")]
const TRIMS: Array[Color] = [Color("FFC233"), Color("F2F4F8"), Color("2B303B"), Color("FF7A1F"),
		Color("36C46B"), Color("1FC8D6"), Color("9B4DFF"), Color("FF5FB0")]
const TABS: Array[Array] = [["cube", "Khung xe"], ["gun", "Vũ khí"]]

var _screen := UiStyle.Screen.new()
var _cards: Dictionary[StringName, PartCard] = {}
var _icon_map := {}
var _selected := &""
var _points_left := INF
var _enemy := ""

var _undo: Button
var _redo: Button
var _mirror: Button
var _preset_button: Button
var _preset_layer: Control
var _preset_panel: PanelContainer
var _preset_list: VBoxContainer
var _slot_names: Array[Label] = []
var _slot_opens: Array[Button] = []
var _budget_value: Label
var _budget_bar: UiStyle.Meter
var _budget_picks: Dictionary[int, Button] = {}
var _dots: Array[Array] = [[], []]   ## nút màu thân, nút màu viền
var _stat_values: Dictionary[String, Label] = {}
var _warning_box: PanelContainer
var _warning_list: VBoxContainer
var _warnings_shown := PackedStringArray()
var _enemy_scroll: ScrollContainer
var _enemy_list: VBoxContainer
var _fight: Button
var _test: Button
var _palette: HBoxContainer
var _tab := 0
var _tab_buttons: Array[Button] = []
var _tip: PanelContainer
var _tip_title: Label
var _tip_hint: Label
var _tip_stats: Dictionary[String, Label] = {}
var _toast: PanelContainer
var _toast_icon: TextureRect
var _toast_text: Label
var _toast_tween: Tween


func _init() -> void:
	layer = 10
	# Vẫn bấm được khi game tạm dừng cây cảnh.
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_screen)
	_build_hint_line()
	_build_toolbar()
	_build_stats()
	_build_fight()
	_build_palette()
	_build_tip()
	_build_toast()
	_build_preset_menu()


func setup(parts: Array[PartDef], presets: Array[Dictionary], enemies: Array[Dictionary]) -> void:
	_fill_palette(parts)
	_fill_presets(presets)
	_fill_enemies(enemies)


func set_icons(icons: Dictionary) -> void:
	_icon_map = icons
	for id in _cards:
		_cards[id].set_art(icons.get(id))


func set_selected(id: StringName) -> void:
	_selected = id
	if _cards.has(id):
		show_tab(1 if _cards[id].def.armed() else 0)
	_refresh_cards()


## Bảng khối chia hai ngăn: 0 = khung xe, 1 = vũ khí.
func show_tab(tab: int) -> void:
	_tab = tab
	for i in _tab_buttons.size():
		_tab_buttons[i].set_pressed_no_signal(i == tab)
	for card: PartCard in _cards.values():
		card.visible = int(card.def.armed()) == tab
	_tip.hide()


func next_tab() -> void:
	show_tab(1 - _tab)


## Các món đang bày trong ngăn đang mở, theo thứ tự phím số.
func parts_shown() -> Array[PartDef]:
	var out: Array[PartDef] = []
	for card: PartCard in _cards.values():
		if card.visible:
			out.append(card.def)
	return out


func set_paint(paint: Color, trim: Color) -> void:
	for row in 2:
		var now := trim if row == 1 else paint
		for dot: Button in _dots[row]:
			dot.set_pressed_no_signal((dot.get_meta(&"color") as Color).is_equal_approx(now))


func set_mirror(on: bool) -> void:
	_mirror.set_pressed_no_signal(on)


func set_undo(can_undo: bool, can_redo: bool) -> void:
	_undo.disabled = not can_undo
	_redo.disabled = not can_redo


func set_slots(names: PackedStringArray) -> void:
	for i in SLOTS:
		var slot_name := names[i] if i < names.size() else ""
		var empty := slot_name.is_empty()
		_slot_names[i].text = "Ô %d trống" % (i + 1) if empty else slot_name
		_slot_names[i].tooltip_text = "" if empty else "Ô %d: %s" % [i + 1, slot_name]
		_slot_names[i].modulate.a = 0.6 if empty else 1.0
		_slot_opens[i].disabled = empty


func set_stats(stats: Dictionary) -> void:
	var cost: int = stats.get("cost", 0)
	var budget: int = stats.get("budget", 0)
	var free := budget <= 0
	var over := not free and cost > budget
	_points_left = INF if free else float(budget - cost)
	_budget_value.text = str(cost) if free else "%d/%d" % [cost, budget]
	_budget_bar.visible = not free
	for points in _budget_picks:
		_budget_picks[points].set_pressed_no_signal(points == budget)
	_budget_value.add_theme_color_override(&"font_color", UiStyle.RED if over else UiStyle.YELLOW)
	_budget_bar.color = UiStyle.RED if over else UiStyle.YELLOW
	_budget_bar.set_ratio(float(cost) / maxf(budget, 1.0))
	_stat_values.blocks.text = UiStyle.number(stats.get("blocks", 0))
	_stat_values.mass.text = UiStyle.number(stats.get("mass", 0.0)) + " kg"
	_stat_values.top_speed.text = UiStyle.number(stats.get("top_speed", 0.0)) + " km/h"
	_stat_values.hp.text = UiStyle.number(stats.get("hp", 0.0))
	_stat_values.dps.text = UiStyle.number(stats.get("dps", 0.0)) + "/giây"

	var can_fight: bool = stats.get("can_fight", true)
	_show_warnings(stats.get("warnings", PackedStringArray()), can_fight)
	for button: Button in [_fight, _test]:
		button.disabled = not can_fight
		button.tooltip_text = "" if can_fight else "Xe chưa chạy được, xem cảnh báo ở bảng bên trái"
		(button.get_child(0) as CanvasItem).modulate.a = 1.0 if can_fight else 0.4
	_refresh_cards()


func toast(text: String, is_error := false) -> void:
	_toast_text.text = text
	Sfx.ui(&"ui_error" if is_error else &"ui_ok")
	_toast_icon.texture = UiStyle.icon("warn" if is_error else "info", 24)
	_toast.theme_type_variation = &"ToastError" if is_error else &"Toast"
	_toast.show()
	_toast.modulate.a = 1.0
	if _toast_tween:
		_toast_tween.kill()
	if not is_inside_tree():
		return
	_toast.offset_transform_position = Vector2(0, -24)
	_toast.modulate.a = 0.0
	_toast_tween = create_tween().set_ignore_time_scale()
	_toast_tween.tween_property(_toast, "offset_transform_position", Vector2.ZERO, 0.22) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_toast_tween.parallel().tween_property(_toast, "modulate:a", 1.0, 0.12)
	# Câu dài thì cho đọc lâu hơn.
	_toast_tween.tween_interval(1.6 + text.length() * 0.03)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.25)
	_toast_tween.tween_callback(_toast.hide)


func selected_enemy() -> String:
	return _enemy


## Chọn sẵn một đối thủ, ví dụ khi từ trận đấu quay về xưởng. Không phát tín hiệu.
func select_enemy(key: String) -> void:
	for row: Button in _enemy_list.get_children():
		if row.get_meta(&"key") == key:
			row.button_pressed = true


# --- Thanh công cụ ---

func _build_toolbar() -> void:
	var bar := UiStyle.panel(&"Bar")
	UiStyle.dock(bar, Vector2(0.5, 0.0), Vector2(0, TOOLBAR_TOP))
	_screen.add_child(bar)
	var line := UiStyle.row(8)
	bar.add_child(line)

	_undo = _tool(line, "", "undo", "Hoàn tác (Ctrl+Z)", undo_pressed.emit)
	_redo = _tool(line, "", "redo", "Làm lại (Ctrl+Y)", redo_pressed.emit)
	set_undo(false, false)
	line.add_child(VSeparator.new())

	_mirror = UiStyle.button("Đối xứng", "mirror", &"ToggleButton")
	_mirror.toggle_mode = true
	_mirror.tooltip_text = "Đặt khối ở cả hai bên trái và phải cùng lúc"
	_mirror.toggled.connect(func(on: bool) -> void: mirror_toggled.emit(on))
	UiStyle.add_key(_mirror, "M")
	line.add_child(_mirror)
	_tool(line, "Xóa hết", "trash", "Gỡ mọi khối, chỉ giữ lại lõi", clear_pressed.emit)
	line.add_child(VSeparator.new())

	_preset_button = _tool(line, "Xe mẫu", "car", "Mở một xe dựng sẵn để sửa", _toggle_preset_menu)
	for i in SLOTS:
		_build_slot(line, i)
	set_slots(PackedStringArray())
	line.add_child(VSeparator.new())
	line.add_child(SoundButton.new(_screen))


func _tool(line: Control, text: String, icon_name: String, tip: String, action: Callable) -> Button:
	var button := UiStyle.button(text, icon_name)
	button.tooltip_text = tip
	button.pressed.connect(action)
	line.add_child(button)
	return button


func _build_slot(line: Control, index: int) -> void:
	var well := UiStyle.panel(&"Inset")
	line.add_child(well)
	var content := UiStyle.row(4)
	well.add_child(content)
	var title := UiStyle.label("", &"Strong")
	title.custom_minimum_size.x = 92
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	# Label mặc định bỏ qua chuột nên không hiện được tên đầy đủ khi rê vào.
	title.mouse_filter = Control.MOUSE_FILTER_PASS
	content.add_child(title)
	_slot_names.append(title)
	_tool(content, "", "save", "Lưu xe đang lắp vào ô %d" % (index + 1), slot_saved.emit.bind(index))
	_slot_opens.append(_tool(content, "", "open", "Mở xe ở ô %d" % (index + 1), slot_loaded.emit.bind(index)))


# --- Xe mẫu ---

func _build_preset_menu() -> void:
	# Tấm chắn trong suốt: bấm ra ngoài là đóng bảng, không lỡ tay đặt khối xuống cảnh 3D.
	_preset_layer = Control.new()
	UiStyle.block_mouse(_preset_layer)
	_preset_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_preset_layer.hide()
	_preset_layer.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			_preset_layer.hide())
	_screen.add_child(_preset_layer)
	_preset_panel = UiStyle.panel(&"Solid")
	_preset_panel.custom_minimum_size.x = 340
	_preset_layer.add_child(_preset_panel)
	_preset_list = UiStyle.column(8)
	_preset_panel.add_child(_preset_list)


func _fill_presets(presets: Array[Dictionary]) -> void:
	_clear(_preset_list)
	for preset in presets:
		var row := _choice_row(preset, 300)
		row.pressed.connect(func() -> void:
			_preset_layer.hide()
			preset_chosen.emit(preset.key))
		_preset_list.add_child(row)
	_preset_button.disabled = presets.is_empty()


func _toggle_preset_menu() -> void:
	_preset_layer.visible = not _preset_layer.visible
	var below := _to_screen(_preset_button) + Vector2(0, _preset_button.size.y + 18)
	UiStyle.dock(_preset_panel, Vector2.ZERO, below)


# --- Chỉ số xe ---

func _build_stats() -> void:
	var panel := UiStyle.panel()
	panel.custom_minimum_size.x = SIDE_WIDTH
	UiStyle.dock(panel, Vector2.ZERO, Vector2(EDGE, SIDE_TOP))
	_screen.add_child(panel)
	var list := UiStyle.column(10)
	panel.add_child(list)

	var head := UiStyle.row(8)
	list.add_child(head)
	head.add_child(UiStyle.picture("nut", 24, UiStyle.YELLOW))
	head.add_child(UiStyle.label("Điểm", &"Title"))
	head.add_child(UiStyle.spacer())
	_budget_value = UiStyle.label("0/0", &"Value")
	_budget_value.add_theme_font_size_override(&"font_size", 24)
	head.add_child(_budget_value)
	_budget_bar = UiStyle.Meter.new(18)
	_budget_bar.snap(0.0)
	list.add_child(_budget_bar)
	var picks := UiStyle.row(5)
	list.add_child(picks)
	for points in BUDGETS:
		var pick := UiStyle.button("Tự do" if points == 0 else str(points), "", &"ToggleButton")
		pick.toggle_mode = true
		pick.add_theme_font_size_override(&"font_size", 15)
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pick.tooltip_text = "Lắp bao nhiêu cũng được" if points == 0 else "Giới hạn %d điểm" % points
		pick.pressed.connect(func() -> void: budget_chosen.emit(points))
		picks.add_child(pick)
		_budget_picks[points] = pick

	_paint_row(list, "Màu thân", PAINTS, 0)
	_paint_row(list, "Màu viền", TRIMS, 1)

	var rows := UiStyle.column(8)
	list.add_child(rows)
	_stat_row(rows, "blocks", "cube", "Số khối")
	_stat_row(rows, "mass", "weight", "Khối lượng")
	_stat_row(rows, "top_speed", "speed", "Tốc độ")
	_stat_row(rows, "hp", "heart", "Máu")
	_stat_row(rows, "dps", "aim", "Hỏa lực")

	_warning_box = UiStyle.panel(&"WarnBox")
	_warning_box.hide()
	list.add_child(_warning_box)
	_warning_list = UiStyle.column(6)
	_warning_box.add_child(_warning_list)


func _paint_row(list: Control, text: String, colors: Array[Color], row: int) -> void:
	var line := UiStyle.row(5)
	line.tooltip_text = text
	list.add_child(line)
	for color in colors:
		var dot := Button.new()
		dot.focus_mode = Control.FOCUS_NONE
		dot.toggle_mode = true
		dot.custom_minimum_size = Vector2(26, 26 if row == 0 else 18)
		dot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		dot.tooltip_text = text
		dot.set_meta(&"color", color)
		var plain := UiStyle.box(color, 8, Vector2.ZERO)
		var chosen := UiStyle.outlined(UiStyle.box(color, 8, Vector2.ZERO), Color.WHITE, 3)
		for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
			dot.add_theme_stylebox_override(state, plain if state == &"normal" else chosen)
		dot.pressed.connect(func() -> void: paint_chosen.emit(color, row == 1))
		line.add_child(dot)
		_dots[row].append(dot)


func _stat_row(rows: Control, key: String, icon_name: String, text: String) -> void:
	var line := UiStyle.row(10)
	rows.add_child(line)
	line.add_child(UiStyle.picture(icon_name, 22, UiStyle.DIM))
	line.add_child(UiStyle.label(text))
	line.add_child(UiStyle.spacer())
	_stat_values[key] = UiStyle.label("0", &"Value")
	line.add_child(_stat_values[key])


func _show_warnings(warnings: PackedStringArray, can_fight: bool) -> void:
	_warning_box.visible = not warnings.is_empty()
	# Đỏ = phải sửa mới được đấu, vàng = chỉ nhắc nhở.
	_warning_box.theme_type_variation = &"WarnBox" if can_fight else &"ErrorBox"
	var tint := UiStyle.YELLOW if can_fight else Color("FF8A8D")
	if warnings != _warnings_shown:
		_warnings_shown = warnings.duplicate()
		_clear(_warning_list)
		for text in warnings:
			var line := UiStyle.row(8)
			line.add_child(UiStyle.picture("warn", 20))
			var sentence := UiStyle.label(text, &"Hint")
			sentence.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			sentence.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(sentence)
			_warning_list.add_child(line)
	for line in _warning_list.get_children():
		(line.get_child(0) as TextureRect).modulate = tint


# --- Đối thủ và nút đấu ---

func _build_fight() -> void:
	var panel := UiStyle.panel()
	panel.custom_minimum_size.x = SIDE_WIDTH
	UiStyle.dock(panel, Vector2(1.0, 0.0), Vector2(-EDGE, SIDE_TOP))
	_screen.add_child(panel)
	var list := UiStyle.column(10)
	panel.add_child(list)

	list.add_child(UiStyle.label("Đối thủ", &"Title"))
	_enemy_scroll = ScrollContainer.new()
	_enemy_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.add_child(_enemy_scroll)
	_enemy_list = UiStyle.column(8)
	_enemy_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_enemy_scroll.add_child(_enemy_list)
	# Danh sách ngắn thì ôm sát, dài quá thì cuộn.
	_enemy_list.minimum_size_changed.connect(func() -> void:
		_enemy_scroll.custom_minimum_size.y = minf(_enemy_list.get_combined_minimum_size().y, ENEMY_LIST_MAX))

	_fight = UiStyle.button("ĐẤU", "", &"YellowButton")
	_fight.add_theme_font_size_override(&"font_size", 42)
	_fight.custom_minimum_size.y = 88
	_fight.pressed.connect(func() -> void: fight_pressed.emit(_enemy))
	UiStyle.add_key(_fight, "Enter")
	list.add_child(_fight)
	_test = UiStyle.button("Lái thử", "", &"BlueButton")
	_test.custom_minimum_size.y = 54
	_test.pressed.connect(test_pressed.emit)
	UiStyle.add_key(_test, "F")
	list.add_child(_test)


func _fill_enemies(enemies: Array[Dictionary]) -> void:
	_clear(_enemy_list)
	var kept := _enemy
	_enemy = ""
	var group := ButtonGroup.new()
	for enemy in enemies:
		var row := _choice_row(enemy, SIDE_WIDTH - 64)
		row.toggle_mode = true
		row.button_group = group
		row.set_meta(&"key", enemy.key)
		row.toggled.connect(func(on: bool) -> void:
			if on:
				_enemy = enemy.key)
		_enemy_list.add_child(row)
	if not enemies.is_empty():
		var known := enemies.any(func(enemy: Dictionary) -> bool: return enemy.key == kept)
		select_enemy(kept if known else str(enemies[0].key))


## Dòng chọn gồm tên và một câu mô tả.
func _choice_row(info: Dictionary, text_width: float) -> Button:
	var row := UiStyle.button("", "", &"RowButton")
	var texts := UiStyle.column(0)
	texts.add_child(UiStyle.label(info.get("title", ""), &"Strong"))
	var hint_text: String = info.get("hint", "")
	if hint_text:
		var hint := UiStyle.label(hint_text, &"Small")
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.custom_minimum_size.x = text_width
		texts.add_child(hint)
	UiStyle.fill_button(row, texts, Vector2(14, 8))
	return row


# --- Bảng khối ---

func _build_palette() -> void:
	var tray := UiStyle.panel(&"Bar")
	UiStyle.dock(tray, Vector2(0.5, 1.0), Vector2(0, -PALETTE_BOTTOM))
	_screen.add_child(tray)
	var line := UiStyle.row(12)
	tray.add_child(line)
	var tabs := UiStyle.column(6)
	line.add_child(tabs)
	for i in TABS.size():
		var tab := UiStyle.button(TABS[i][1], TABS[i][0], &"ToggleButton")
		tab.toggle_mode = true
		tab.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tab.custom_minimum_size.x = 128
		tab.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tab.pressed.connect(show_tab.bind(i))
		tabs.add_child(tab)
		_tab_buttons.append(tab)
	_palette = UiStyle.row(8)
	line.add_child(_palette)


func _fill_palette(parts: Array[PartDef]) -> void:
	_clear(_palette)
	_cards.clear()
	var shown := parts.filter(func(part: PartDef) -> bool: return part.order >= 0)
	shown.sort_custom(func(a: PartDef, b: PartDef) -> bool: return a.order < b.order)
	# Nhiều loại khối hơn thì thẻ hẹp lại cho vừa một hàng.
	var weapons := shown.filter(func(part: PartDef) -> bool: return part.armed()).size()
	var most := maxi(1, maxi(weapons, shown.size() - weapons))
	var width := clampf((UiStyle.Screen.BASE.x - 210.0) / most - 8.0, 76.0, 124.0)
	var placed := [0, 0]
	for i in shown.size():
		placed[int(shown[i].armed())] += 1
		var card := PartCard.new(shown[i], placed[int(shown[i].armed())], width)
		card.pressed.connect(func() -> void:
			# Thẻ chỉ sáng khi game gọi set_selected(), bấm chưa chắc đã chọn được.
			card.set_pressed_no_signal(_selected == card.def.id)
			part_selected.emit(card.def.id))
		UiStyle.add_sound(card)
		card.mouse_entered.connect(_show_tip.bind(card))
		card.mouse_exited.connect(_tip.hide)
		_cards[card.def.id] = card
		_palette.add_child(card)
	show_tab(_tab)
	set_icons(_icon_map)
	_refresh_cards()


func _refresh_cards() -> void:
	for id in _cards:
		_cards[id].refresh(id == _selected, _cards[id].def.cost <= _points_left)


func _build_tip() -> void:
	_tip = UiStyle.panel(&"Solid")
	_tip.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	_tip.custom_minimum_size.x = 320
	_tip.hide()
	_screen.add_child(_tip)
	var list := UiStyle.column(6)
	_tip.add_child(list)
	_tip_title = UiStyle.label("", &"Title")
	list.add_child(_tip_title)
	_tip_hint = UiStyle.label("")
	_tip_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_hint.custom_minimum_size.x = 284
	list.add_child(_tip_hint)
	var line := UiStyle.row(6)
	list.add_child(line)
	for key: String in ["nut", "heart", "weight"]:
		line.add_child(UiStyle.picture(key, 18, UiStyle.YELLOW if key == "nut" else UiStyle.DIM))
		_tip_stats[key] = UiStyle.label("", &"Strong")
		line.add_child(_tip_stats[key])
		line.add_child(UiStyle.spacer())


func _show_tip(card: PartCard) -> void:
	_tip_title.text = card.def.title
	_tip_hint.text = card.def.hint
	_tip_hint.visible = not card.def.hint.is_empty()
	_tip_stats.nut.text = "%d điểm" % card.def.cost
	_tip_stats.heart.text = "%s máu" % UiStyle.number(card.def.hp)
	_tip_stats.weight.text = "%s kg" % UiStyle.number(card.def.mass)
	# Nằm giữa hai bảng bên, kẻo thẻ ở rìa che mất nút Lái thử.
	var margin := EDGE + SIDE_WIDTH + 12.0 + _tip.custom_minimum_size.x / 2.0
	var x := clampf(_to_screen(card).x + card.size.x / 2.0, margin, _screen.size.x - margin)
	# Neo mép dưới ngay trên bảng khối, câu dài thì khung nở lên trên.
	var tray_height := (_palette.get_parent() as Control).size.y
	UiStyle.dock(_tip, Vector2(0.0, 1.0), Vector2(x, -PALETTE_BOTTOM - tray_height - 18.0))
	_tip.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_tip.show()


# --- Phần còn lại ---

func _build_hint_line() -> void:
	var strip := UiStyle.hint_line(HINTS)
	UiStyle.dock(strip, Vector2(0.5, 1.0), Vector2(0, -10))
	_screen.add_child(strip)


func _build_toast() -> void:
	_toast = UiStyle.panel(&"Toast")
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.offset_transform_enabled = true
	_toast.hide()
	UiStyle.dock(_toast, Vector2(0.5, 0.0), Vector2(0, SIDE_TOP))
	_screen.add_child(_toast)
	var line := UiStyle.row(10)
	_toast.add_child(line)
	_toast_icon = UiStyle.picture("info", 24)
	line.add_child(_toast_icon)
	_toast_text = UiStyle.label("", &"Strong")
	line.add_child(_toast_text)


## Vị trí của một nút tính theo toạ độ của _screen (đã trừ phần thu nhỏ).
func _to_screen(node: Control) -> Vector2:
	return _screen.get_global_transform().affine_inverse() * node.global_position


func _clear(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


## Thẻ của một loại khối trong bảng chọn.
class PartCard extends Button:
	const LIFT := Vector2(0, -10)
	const ART := 86
	const HOTKEYS := "1234567890"

	var def: PartDef
	var _art: TextureRect
	var _title: Label
	var _cost: Label

	func _init(part: PartDef, hotkey: int, width: float) -> void:
		def = part
		theme_type_variation = &"CardButton"
		focus_mode = Control.FOCUS_NONE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		toggle_mode = true
		offset_transform_enabled = true
		custom_minimum_size.x = width
		var list := UiStyle.column(0)
		_art = UiStyle.picture("cube", ART)
		_art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		list.add_child(_art)
		set_art(null)
		_title = UiStyle.label(part.title, &"Strong")
		_title.add_theme_font_size_override(&"font_size", 16)
		_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		list.add_child(_title)
		var price := UiStyle.row(5)
		price.alignment = BoxContainer.ALIGNMENT_CENTER
		price.add_child(UiStyle.picture("nut", 16, UiStyle.YELLOW))
		_cost = UiStyle.label(str(part.cost), &"Value")
		_cost.add_theme_font_size_override(&"font_size", 18)
		price.add_child(_cost)
		list.add_child(price)
		UiStyle.fill_button(self, list, Vector2(4, 6))
		if hotkey <= HOTKEYS.length():
			var cap := UiStyle.keycap(HOTKEYS[hotkey - 1])
			cap.position = Vector2(8, 7)
			add_child(cap)

	func set_art(texture: Texture2D) -> void:
		# Chưa có ảnh thì tạm dùng hình khối lập phương mờ.
		_art.texture = texture if texture else UiStyle.icon("cube", ART)
		_art.self_modulate.a = 1.0 if texture else 0.25

	func refresh(selected: bool, affordable: bool) -> void:
		set_pressed_no_signal(selected)
		offset_transform_position = LIFT if selected else Vector2.ZERO
		_art.modulate = Color.WHITE if affordable else Color(0.55, 0.6, 0.7, 0.5)
		_title.modulate.a = 1.0 if affordable else 0.5
		_cost.add_theme_color_override(&"font_color", UiStyle.YELLOW if affordable else Color("FF8A8D"))
