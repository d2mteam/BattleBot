extends Node

## Chuyển qua lại giữa xưởng và trận đấu.

var _screen: Node


func _ready() -> void:
	Sfx.load_settings()
	Sfx.warm_up()
	open_garage()


func open_garage() -> void:
	var garage := BuildMode.new()
	garage.test_requested.connect(func(mine: Blueprint) -> void:
		open_battle(mine, BuildMode.sample("starter"), true))
	garage.fight_requested.connect(func(mine: Blueprint, foe: Blueprint) -> void:
		open_battle(mine, foe, false))
	_show(garage)


func open_battle(mine: Blueprint, foe: Blueprint, testing: bool) -> void:
	var battle := Battle.create(mine, foe, testing)
	battle.leave_pressed.connect(open_garage)
	battle.rematch_pressed.connect(open_battle.bind(mine, foe, testing))
	_show(battle)


func _show(next: Node) -> void:
	if _screen != null:
		_screen.queue_free()
	_screen = next
	add_child(next)
