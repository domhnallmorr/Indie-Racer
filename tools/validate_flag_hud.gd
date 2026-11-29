extends SceneTree

func _initialize() -> void:
	call_deferred("validate")

func validate() -> void:
	var hud = load("res://game/ui/flag_hud.gd").new()
	var session = load("res://game/race/session.gd").new()
	var control = load("res://game/race/race_control.gd").new()
	root.add_child(hud)
	hud.configure(session, control)
	assert(not hud.visible)
	session.start_race(10)
	session.show_green()
	assert(hud.visible and hud.flag == hud.Flag.GREEN)
	hud._process(1.0)
	assert(hud.modulate.a == 1.0)
	control.yellow_out.emit()
	assert(hud.flag == hud.Flag.YELLOW and hud.elapsed == 0.0)
	control.green_flag.emit()
	assert(hud.flag == hud.Flag.GREEN)
	control.yellow_out_debris.emit()
	assert(hud.flag == hud.Flag.YELLOW)
	hud._process(hud.DURATION)
	assert(not hud.visible and not hud.is_processing())
	control.restart_cancelled.emit()
	assert(hud.visible and hud.flag == hud.Flag.YELLOW)
	session.finish_race()
	assert(hud.flag == hud.Flag.CHEQUERED)
	hud._process(hud.DURATION - 0.2)
	assert(hud.visible and hud.modulate.a > 0.0 and hud.modulate.a < 1.0)
	hud._process(0.3)
	assert(not hud.visible)
	if "--capture" in OS.get_cmdline_user_args():
		root.size = Vector2i(640, 240)
		for kind in [hud.Flag.GREEN, hud.Flag.YELLOW, hud.Flag.CHEQUERED]:
			hud.fly(kind)
			hud._process(0.7)
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://builds/flag_%d.png" % kind)
	session.free()
	control.free()
	print("FLAG HUD PASSED: start, restart, both cautions, cancelled restart, finish, replacement and expiry.")
	quit()
