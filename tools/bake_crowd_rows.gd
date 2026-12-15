extends SceneTree
# Bake the far rows and the flat stand surface from the same transparent cutouts.
func _initialize() -> void:
	var people := Image.load_from_file("res://shared/textures/race_fans.png")
	var rng := RandomNumberGenerator.new()
	rng.seed = 20010527
	var strip := Image.create_empty(64*24,36,false,Image.FORMAT_RGBA8)
	var bank := Image.create_empty(1536,768,false,Image.FORMAT_RGBA8)
	bank.fill(Color("5b5c59"))
	for row in range(25):
		for seat in range(64):
			var id := rng.randi_range(0,55)
			var person := people.get_region(Rect2i(id%8*128,id/8*192,128,192))
			if rng.randf() < .5: person.flip_x()
			if row == 0:
				person.resize(24,36,Image.INTERPOLATE_LANCZOS)
				strip.blit_rect(person,person.get_used_rect(),Vector2i(seat*24,0)+person.get_used_rect().position)
			else:
				if rng.randf() < .075: continue
				person.resize(29,48,Image.INTERPOLATE_LANCZOS)
				bank.blend_rect(person,Rect2i(0,0,29,48),Vector2i(seat*24-2,(row-1)*32+rng.randi_range(-2,2)))
	strip.save_png("res://shared/textures/race_fans_row.png")
	bank.save_png("res://shared/textures/race_fans_bank.png")
	quit()
