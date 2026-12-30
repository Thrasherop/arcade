extends SceneTree
## Throws the hoops ball from everywhere around the machine, in every direction, and checks that it never goes through a wall.
##   godot --headless --path room --script <here> -- <dist>
func _init() -> void: _run.call_deferred()

func _run() -> void:
	var script := GDScript.new(); script.source_code = "extends \"res://main.gd\"\nvar given := {}\nfunc start() -> void:\n\tdata = given\n\tsuper()\n"; script.reload()
	var host: Node3D = script.new(); host.given = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0] + "/catalog.json")); root.add_child(host); await create_timer(0.5).timeout
	var fun: Node3D = null; for n: Node in host.find_children("*", "Node3D", true, false): if "kind" in n and n.kind == "hoops": fun = n
	var ball: Node3D = fun.parts.ball; var space := host.get_world_3d().direct_space_state; var thrown := 0; var walls := 0; var through := 0; var scored := 0; var own: Array[RID] = [host.walker.get_rid()]
	for n: Node in fun.get_parent().get_children(): if n is StaticBody3D: own.append((n as StaticBody3D).get_rid())
	host.walker.set_physics_process(false)
	for back: float in [0.9, 1.6, 2.6]:
		for turn in 16:
			for pitch: float in [-0.5, 0.0, 0.5, 1.1]:
				host.walker.global_position = fun.to_global(Vector3(0.3, 0.05, back)); host.walker.yaw = fun.global_rotation.y + TAU * turn / 16.0; host.walker.pitch = pitch; host.walker.settle(); await process_frame
				if host.held.is_empty(): fun._ball()
				if host.held.is_empty(): continue
				fun._throw(); thrown += 1; var was := ball.global_position; var eye: Vector3 = host.walker.cam.global_position; var bad := not space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, was, 0xFFFFFFFF, own)).is_empty(); var row: int = fun.row
				for i in 200:
					if not fun.fly: break
					var v: Vector3 = fun.v; fun._bounce(ball, 0.02); if not fun.fly: break
					if fun.v.normalized().dot(v.normalized()) < 0.7: walls += 1
					bad = bad or not space.intersect_ray(PhysicsRayQueryParameters3D.create(was, ball.global_position, 0xFFFFFFFF, own)).is_empty(); was = ball.global_position
				if fun.row > row: scored += 1
				through += 1 if bad else 0; fun.fly = false; await create_timer(0.02).timeout; ball.get_parent().remove_child(ball); (fun.parts.hoops as Node3D).get_parent().add_child(ball); ball.transform = fun.rest.ball
	host.walker.global_position = fun.to_global(Vector3(0, 0.05, 1.6)); var to: Vector3 = fun.to_global(fun.HOOP) - (host.walker.global_position + Vector3(0, 1.62, 0)); host.walker.yaw = atan2(-to.x, -to.z); host.walker.pitch = atan2(to.y, Vector2(to.x, to.z).length()); host.walker.settle(); await process_frame; fun.row = 0; fun._ball(); fun._throw()
	for i in 200: if fun.fly: fun._bounce(ball, 0.016)
	print("%d throws, thrown back %d times" % [thrown, walls]); print("ok   " if through == 0 and thrown > 150 and walls > 50 else "FAIL ", "the ball never goes through a wall", "" if through == 0 else ", but it did %d times" % through); print("ok   " if fun.row == 1 else "FAIL ", "looking at the ring still scores")
	quit(0 if through == 0 and fun.row == 1 else 1)
