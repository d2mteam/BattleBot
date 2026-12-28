class_name PartDef
extends Resource

## Thông số của một loại linh kiện. Mỗi món là một file .tres trong data/parts/,
## mở bằng Inspector để chỉnh máu, khối lượng, sát thương...
##
## Hệ trục của món khi chưa xoay: -Z là phía trước, +Y là lên, một ô = 0.5 m.

enum Kind { CORE, STRUCTURE, WHEEL, ENGINE, GUN, SAW, BOMB, CANNON, LASER,
		ROCKET, FLAME, TESLA, PUNCH, MINE }

@export var id: StringName
@export var title := ""
@export_multiline var hint := ""
@export var kind := Kind.STRUCTURE
## Thứ tự trong bảng chọn. Số âm = không hiện trong bảng (lõi).
@export var order := 0
@export var model: PackedScene

@export_group("Lưới")
## Các ô món này chiếm, tính từ ô gốc (0, 0, 0).
@export var cells: Array[Vector3i] = [Vector3i.ZERO]
## Mặt gắn chính: khi đặt, mặt này tự quay về phía khối đang được trỏ vào.
## (0, 0, 0) = mặt nào cũng được, giữ nguyên hướng.
@export var mount_dir := Vector3i.ZERO
## Các mặt nối được với khối khác. Rỗng = cả 6 mặt.
@export var open_dirs: Array[Vector3i] = []
## Chỉ ô gốc mới nối được (ví dụ nòng súng, đĩa cưa thì không).
@export var anchor_only := false
## Trục mà mô hình đối xứng qua, dùng khi lắp đối xứng trái/phải.
@export var mirror_axis := Vector3.AXIS_X

@export_group("Chỉ số")
@export var mass := 10.0
@export var hp := 100.0
@export var cost := 0

@export_group("Va chạm")
@export var shapes: Array[Shape3D] = []
@export var shape_transforms: Array[Transform3D] = []

@export_group("Bánh xe")
@export var wheel_radius := 0.0
## Hệ số ma sát của lốp.
@export var wheel_grip := 1.0

@export_group("Động cơ")
## Lực kéo tối đa (N) và công suất (W).
@export var drive_force := 0.0
@export var drive_power := 0.0

@export_group("Vũ khí")
## Súng, điện, găng: mỗi phát. Cưa, laze, lửa: mỗi giây. Bom, mìn, đại bác, tên lửa: tại tâm nổ.
@export var damage := 0.0
## Số lần bắn mỗi giây. Riêng laze: phần thời gian tia bật (0..1).
@export var rate := 0.0
## Tầm hoạt động (m).
@export var reach := 0.0
@export var blast_radius := 0.0
## Đẩy địch: mỗi viên trúng (súng, N·s), lực hất (cưa, N), sức nổ (bom, đại bác, N·s).
@export var kick := 0.0
## Độ giật: đẩy ngược lại xe mình mỗi phát (N·s).
@export var recoil := 0.0


## Món biết ngắm, bóp cò mới bắn.
func shoots() -> bool:
	return kind in [Kind.GUN, Kind.CANNON, Kind.LASER, Kind.ROCKET, Kind.FLAME]


## Món phải chạm vào địch mới đánh được.
func brawls() -> bool:
	return kind in [Kind.SAW, Kind.PUNCH]


## Món chỉ với tới địch ở gần.
func short_range() -> bool:
	return kind in [Kind.FLAME, Kind.TESLA]


func armed() -> bool:
	return kind >= Kind.GUN


## Sát thương trung bình mỗi giây, để ghi trong xưởng. Bom và mìn không tính.
func dps() -> float:
	match kind:
		Kind.SAW, Kind.FLAME:
			return damage
		Kind.BOMB, Kind.MINE:
			return 0.0
	return damage * rate


func open_faces() -> Array[Vector3i]:
	return open_dirs if not open_dirs.is_empty() else GridRot.DIRS
