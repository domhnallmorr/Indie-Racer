extends SceneTree
## Enumerates hardware only; never acquires a wheel or applies force.
func _initialize() -> void:
	call_deferred("probe")

func probe() -> void:
	var error := GDExtensionManager.load_extension("res://game/input/native/indy_ffb.gdextension")
	assert(error in [GDExtensionManager.LOAD_STATUS_OK,GDExtensionManager.LOAD_STATUS_ALREADY_LOADED])
	var backend = ClassDB.instantiate("IndyForceFeedback")
	print("DIRECTINPUT FFB DEVICES: ",backend.devices())
	print("DIRECTINPUT STATUS: ",backend.status())
	await create_timer(2).timeout
	for device in Input.get_connected_joypads():
		print("GODOT INPUT: ",Input.get_joy_name(device)," guid=",Input.get_joy_guid(device)," info=",Input.get_joy_info(device))
	quit()
