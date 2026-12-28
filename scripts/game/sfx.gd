class_name Sfx
extends RefCounted

## Âm thanh. Gọi thẳng, không cần tạo gì trước:
##   Sfx.play(world, &"boom", pos)         tiếng kêu một lần, phát ra từ một chỗ trong sân
##   Sfx.hold(node, &"saw", 1.0)           tiếng kéo dài bám theo node, gọi mỗi nhịp với độ to 0..1
##   Sfx.ui(&"ui_click")                   tiếng giao diện, không có vị trí
##   Sfx.music(&"battle")                  đổi nhạc nền
##
## Muốn chỉnh to nhỏ: sửa cột đầu trong BOOK. Muốn thay tiếng: chép đè file cùng tên trong
## assets/audio/. Mọi file đã được cân về cùng một độ to, nên số trong BOOK so được với nhau.

const DIR := "res://assets/audio/"

## tên: [độ to (dB), số bản khác nhau, tối đa cùng lúc, cách nhau ít nhất (giây)]
const BOOK := {
	# vũ khí
	&"gun": [-9.0, 3, 10, 0.03],
	&"tink": [-14.0, 3, 5, 0.07],
	&"cannon": [1.0, 2, 4, 0.05],
	&"rocket": [-6.0, 2, 6, 0.05],
	&"laser_charge": [-7.0, 1, 3, 0.1],
	&"laser_start": [-2.0, 1, 3, 0.1],
	&"tesla": [-5.0, 3, 4, 0.05],
	&"punch": [1.0, 2, 4, 0.05],
	&"mine_drop": [-11.0, 1, 3, 0.1],
	&"bomb_throw": [-6.0, 1, 4, 0.05],
	&"boom": [1.0, 3, 8, 0.04],
	# xe
	&"crash": [-4.0, 3, 5, 0.08],
	&"break": [-5.0, 3, 6, 0.05],
	&"core_boom": [6.0, 1, 2, 0.0],
	# tiếng kéo dài
	&"engine": [-13.0, 1, 4, 0.0],
	&"saw": [-19.0, 1, 3, 0.0],
	&"grind": [-7.0, 1, 3, 0.0],
	&"flame": [-7.0, 1, 3, 0.0],
	&"laser": [-9.0, 1, 3, 0.0],
	&"walls": [-9.0, 1, 4, 0.0],
	&"crowd": [-27.0, 1, 1, 0.0],
	# trận đấu
	&"count": [-6.0, 1, 2, 0.0],
	&"go": [-4.0, 1, 1, 0.0],
	&"siren": [-10.0, 1, 1, 0.0],
	&"win": [-4.0, 1, 1, 0.0],
	&"lose": [-5.0, 1, 1, 0.0],
	&"draw": [-6.0, 1, 1, 0.0],
	&"cheer": [-9.0, 1, 1, 1.0],
	&"firework": [-6.0, 3, 4, 0.05],
	# xưởng và nút bấm
	&"ui_hover": [-24.0, 1, 2, 0.04],
	&"ui_click": [-13.0, 1, 3, 0.03],
	&"ui_ok": [-14.0, 1, 1, 0.05],
	&"ui_error": [-12.0, 1, 1, 0.1],
	&"place": [-8.0, 3, 3, 0.03],
	&"remove": [-10.0, 1, 3, 0.03],
	&"turn": [-15.0, 1, 2, 0.03],
	&"spray": [-14.0, 1, 1, 0.05],
	&"start": [-6.0, 1, 1, 0.0],
}
const LOOPS: Array[StringName] = [&"engine", &"saw", &"grind", &"flame", &"laser", &"walls", &"crowd"]
const MUSIC := {&"garage": -11.0, &"battle": -7.0}   ## dB
const NEAR := 11.0              ## trong khoảng này (m) nghe to trọn vẹn, xa hơn thì nhỏ dần
const EFFECTS_BUS := &"HieuUng"
const MUSIC_BUS := &"Nhac"

static var _mute_all := DisplayServer.get_name() == "headless"
static var _streams: Dictionary[StringName, Array] = {}
static var _live: Dictionary[StringName, int] = {}
static var _last: Dictionary[StringName, int] = {}
static var _song: AudioStreamPlayer
static var _song_name := &""


# ------------------------------------------------------------------ phát tiếng
## `gain` cộng thêm vào độ to (dB), `pitch` là cao độ. Mỗi lần kêu lệch đi một chút cho đỡ đều đều.
static func play(world: Node, sound: StringName, at: Vector3, gain := 0.0, pitch := 1.0) -> void:
	if _mute_all or not is_instance_valid(world) or not world.is_inside_tree() or not _may_play(sound):
		return
	var p := AudioStreamPlayer3D.new()
	_place(p)
	p.stream = _pick(sound)
	p.volume_db = BOOK[sound][0] + gain
	p.pitch_scale = pitch * randf_range(0.94, 1.06)
	p.top_level = true
	p.position = at
	_count_in(p, sound)
	p.finished.connect(p.queue_free)
	world.add_child(p)
	p.play()


static func ui(sound: StringName, gain := 0.0) -> void:
	if _mute_all or not _may_play(sound):
		return
	var p := AudioStreamPlayer.new()
	p.bus = EFFECTS_BUS
	p.stream = _pick(sound)
	p.volume_db = BOOK[sound][0] + gain
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	_count_in(p, sound)
	p.finished.connect(p.queue_free)
	_add_to_root(p)  # gắn vào gốc để đổi màn hình tiếng vẫn kêu trọn


## Tiếng kéo dài. Gọi đều với `level` 0..1; về 0 thì tắt dần, node mất thì tiếng mất theo.
static func hold(node: Node3D, sound: StringName, level: float, pitch := 1.0) -> void:
	if _mute_all:
		return
	var hum: Hum = node.get_meta(sound) if node.has_meta(sound) else null
	if hum == null:
		if level <= 0.0 or not node.is_inside_tree() or _live.get(sound, 0) >= BOOK[sound][2]:
			return
		hum = Hum.new()
		_place(hum)
		hum.stream = _pick(sound)
		hum.loudest = db_to_linear(BOOK[sound][0])
		hum.pitch_scale = pitch
		_count_in(hum, sound)
		node.set_meta(sound, hum)
		node.add_child(hum)
	hum.level = level
	hum.pitch = pitch


## Tiếng nền của cả màn hình (khán giả).
static func bed(world: Node, sound: StringName) -> void:
	if _mute_all:
		return
	var p := AudioStreamPlayer.new()
	p.bus = EFFECTS_BUS
	p.stream = _pick(sound)
	p.volume_db = BOOK[sound][0]
	world.add_child(p)
	p.play()


static func music(song: StringName) -> void:
	if _mute_all or song == _song_name:
		return
	_song_name = song
	if is_instance_valid(_song) and _song.is_inside_tree():
		var old := _song
		var out := old.create_tween().set_ignore_time_scale()
		out.tween_property(old, "volume_linear", 0.0, 0.6)
		out.tween_callback(old.queue_free)
	_song = AudioStreamPlayer.new()
	_song.bus = MUSIC_BUS
	_song.process_mode = Node.PROCESS_MODE_ALWAYS
	var stream: AudioStreamOggVorbis = load(DIR + "music_%s.ogg" % song)
	stream.loop = true
	_song.stream = stream
	_song.volume_linear = 0.0
	var fresh := _song
	fresh.ready.connect(func() -> void:
		fresh.create_tween().set_ignore_time_scale() \
				.tween_property(fresh, "volume_linear", db_to_linear(MUSIC[song]), 0.8))
	_add_to_root(fresh)


## Nạp sẵn mọi tiếng (khoảng 12 ms) để giữa trận không bị khựng.
static func warm_up() -> void:
	if not _mute_all:
		for sound: StringName in BOOK:
			_pick(sound)


# ------------------------------------------------------------------ âm lượng
static func volume(bus: StringName) -> float:
	return AudioServer.get_bus_volume_linear(AudioServer.get_bus_index(bus))


static func set_volume(bus: StringName, value: float) -> void:
	AudioServer.set_bus_volume_linear(AudioServer.get_bus_index(bus), value)


static func muted() -> bool:
	return AudioServer.is_bus_mute(0)


static func set_muted(on: bool) -> void:
	AudioServer.set_bus_mute(0, on)


static func load_settings() -> void:
	var file := ConfigFile.new()
	file.load(BuildMode.SETTINGS)
	set_volume(EFFECTS_BUS, clampf(file.get_value("audio", "effects", 1.0), 0.0, 1.0))
	set_volume(MUSIC_BUS, clampf(file.get_value("audio", "music", 1.0), 0.0, 1.0))
	set_muted(file.get_value("audio", "muted", false))


static func save_settings() -> void:
	DirAccess.make_dir_recursive_absolute(BuildMode.SAVE_DIR)
	var file := ConfigFile.new()
	file.load(BuildMode.SETTINGS)  # giữ lại các mục khác trong cùng file
	file.set_value("audio", "effects", volume(EFFECTS_BUS))
	file.set_value("audio", "music", volume(MUSIC_BUS))
	file.set_value("audio", "muted", muted())
	file.save(BuildMode.SETTINGS)


# ------------------------------------------------------------------ phụ
static func _root() -> Window:
	return (Engine.get_main_loop() as SceneTree).root


## Lúc game vừa mở, gốc còn đang dựng cây nên phải đợi hết nhịp mới gắn được.
static func _add_to_root(p: AudioStreamPlayer) -> void:
	p.autoplay = true
	_root().add_child.call_deferred(p)


static func _place(p: AudioStreamPlayer3D) -> void:
	p.bus = EFFECTS_BUS
	p.unit_size = NEAR
	p.max_db = 6.0
	p.attenuation_filter_cutoff_hz = 20500.0  # không lọc bớt tiếng cao khi ở xa
	p.panning_strength = 1.4


static func _pick(sound: StringName) -> AudioStream:
	if not _streams.has(sound):
		var list: Array[AudioStream] = []
		if sound in LOOPS:
			var wav: AudioStreamWAV = load(DIR + "loop_%s.wav" % sound)
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_end = roundi(wav.get_length() * wav.mix_rate)
			list.append(wav)
		elif BOOK[sound][1] == 1:
			list.append(load(DIR + "%s.ogg" % sound))
		else:
			for i: int in BOOK[sound][1]:
				list.append(load(DIR + "%s_%d.ogg" % [sound, i + 1]))
		_streams[sound] = list
	return _streams[sound].pick_random()


## Mười khẩu súng bắn cùng lúc thì chỉ vài tiếng được kêu, nếu không loa sẽ vỡ tiếng.
static func _may_play(sound: StringName) -> bool:
	var now := Time.get_ticks_msec()
	if _live.get(sound, 0) >= BOOK[sound][2] or now - _last.get(sound, -10000) < BOOK[sound][3] * 1000.0:
		return false
	_last[sound] = now
	return true


static func _count_in(p: Node, sound: StringName) -> void:
	_live[sound] = _live.get(sound, 0) + 1
	p.tree_exited.connect(func() -> void: _live[sound] -= 1, CONNECT_ONE_SHOT)


## Tiếng kéo dài: to nhỏ và cao thấp đổi từ từ để không bị lụp bụp.
class Hum extends AudioStreamPlayer3D:
	var level := 0.0
	var pitch := 1.0
	var loudest := 1.0
	var _now := 0.0

	func _ready() -> void:
		volume_linear = 0.0

	func _process(delta: float) -> void:
		_now = move_toward(_now, level, delta * 9.0)
		volume_linear = _now * loudest
		pitch_scale = lerpf(pitch_scale, pitch, 1.0 - exp(-8.0 * delta))
		if _now > 0.0 and not playing:
			play(randf() * stream.get_length())
		elif _now <= 0.0 and playing:
			stop()
