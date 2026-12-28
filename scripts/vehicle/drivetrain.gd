class_name Drivetrain
extends RefCounted

## Lực kéo và lực cản. Trận đấu và bảng số liệu trong xưởng dùng chung công thức này,
## nên tốc độ ghi trong xưởng đúng với tốc độ khi chạy.

const TOP := 15.0


## Lực kéo ở tốc độ `v`: đều ở tốc độ thấp, sau đó giảm dần vì công suất có hạn.
static func pull(v: float, force: float, power: float) -> float:
	if v >= TOP:
		return 0.0
	return minf(force, power / maxf(v, 0.1))


## Xe càng nặng càng ì.
static func drag(v: float, mass: float) -> float:
	return mass * (0.35 + 0.012 * v * v)


static func top_speed(mass: float, force: float, power: float) -> float:
	var v := 0.0
	while v < TOP and pull(v, force, power) > drag(v, mass):
		v += 0.1
	return v
