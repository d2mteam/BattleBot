class_name GridRot
extends RefCounted

## 24 hướng xoay vuông góc trên lưới, đánh số 0..23. Số 0 = không xoay.

const DIRS: Array[Vector3i] = [
	Vector3i.RIGHT, Vector3i.LEFT, Vector3i.UP, Vector3i.DOWN, Vector3i.BACK, Vector3i.FORWARD,
]

static var _all: Array[Basis] = _make()


static func _make() -> Array[Basis]:
	var out: Array[Basis] = []
	var axes: Array[Vector3] = [
		Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.UP, Vector3.DOWN,
	]
	var ups: Array[Vector3] = [
		Vector3.UP, Vector3.RIGHT, Vector3.DOWN, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK,
	]
	for front in axes:
		for up in ups:
			if absf(front.dot(up)) < 0.5:
				out.append(Basis(front.cross(up), up, -front))
	return out


static func basis(rot: int) -> Basis:
	return _all[rot]


static func index_of(b: Basis) -> int:
	for i in _all.size():
		if _all[i].is_equal_approx(b):
			return i
	return 0


static func turn(rot: int, v: Vector3i) -> Vector3i:
	return Vector3i((_all[rot] * Vector3(v)).round())


static func turn_back(rot: int, v: Vector3i) -> Vector3i:
	return Vector3i((_all[rot].transposed() * Vector3(v)).round())


## Hướng xoay để mặt `face` của món quay về phía `toward`. Trong 4 cách, chọn cách
## giữ đầu món hướng về trước nhiều nhất, rồi vặn thêm `twist` lần 90 độ.
static func facing(face: Vector3i, toward: Vector3i, twist := 0) -> int:
	var best := 0
	var best_score := -INF
	for i in _all.size():
		if turn(i, face) != toward:
			continue
		var score := _all[i].z.z * 2.0 + _all[i].y.y
		if score > best_score:
			best_score = score
			best = i
	return index_of(Basis(Vector3(toward), twist * PI * 0.5) * _all[best])


## Hướng xoay của bản soi gương qua mặt phẳng trái/phải của xe.
## Soi gương thì không phải phép xoay, nên bù lại bằng trục đối xứng của chính mô hình.
static func mirrored(rot: int, model_axis: int) -> int:
	var own := Vector3.ONE
	own[model_axis] = -1.0
	return index_of(Basis.from_scale(Vector3(-1, 1, 1)) * _all[rot] * Basis.from_scale(own))
