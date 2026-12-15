extends RefCounted

const SPRITES = preload("res://content/tracks/phoenix/crowd_sprite.gdshader")
const FANS = preload("res://shared/textures/race_fans.png")

# Share GPU resources, but keep exposure and session state local to each stand.
static func create() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SPRITES
	material.set_shader_parameter("fans",FANS)
	material.set_shader_parameter("cheering",0.0)
	return material

# Called only on flag changes. One tween per distinct material, never per fan.
static func cheer(track: Node, finish: bool) -> void:
	var seen := {}
	for batch in track.find_children("*","MultiMeshInstance3D",true,false):
		if not batch.multimesh or not batch.multimesh.mesh is QuadMesh: continue
		var material := batch.multimesh.mesh.material as ShaderMaterial
		if not material or material.shader != SPRITES or seen.has(material): continue
		seen[material] = true
		if material.get_shader_parameter("standing_only"): continue
		var previous := material.get_meta("reaction") as Tween if material.has_meta("reaction") else null
		if previous and previous.is_valid(): previous.kill()
		var tween := track.create_tween()
		material.set_meta("reaction",tween)
		tween.tween_property(material,"shader_parameter/cheering",.56 if finish else .34,1.8)
		if not finish:
			tween.tween_interval(5.0)
			tween.tween_property(material,"shader_parameter/cheering",0.0,4.0)
