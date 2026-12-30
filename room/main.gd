extends "res://kit/host.gd"
## The arcade on its own. In the mall, the mall's main script runs instead and only res://arcade/ is used.

const Arcade := preload("res://arcade/arcade.gd")

func start() -> void:
	note = "Walk up to a machine"
	add_zone(Arcade.new(), Transform3D.IDENTITY, data, Callable(), true)
	walker.place(Vector3(0, 0.05, -1.1), 0.0)
	if js and str(js.spot) != "": stand_at(str(js.spot))
