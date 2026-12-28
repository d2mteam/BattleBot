class_name PlayerDriver
extends Driver


func think(car: Vehicle, _delta: float) -> void:
	car.throttle = Input.get_axis("drive_back", "drive_forward")
	car.steer = Input.get_axis("steer_left", "steer_right")
	car.trigger = Input.is_action_pressed("fire")
	car.blind_fire = true  # người chơi bóp cò thì súng phải nổ, dù đang chĩa đi đâu
	car.throw_bomb = Input.is_action_just_pressed("throw_bomb")
	car.aim_at_target()
